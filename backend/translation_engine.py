import json
import os
from pathlib import Path
from urllib.parse import quote
from urllib.request import Request, urlopen

# Ensure Argos Translate stores packages within the workspace
workspace_data = Path(__file__).resolve().parent / "data" / "argos"
os.environ["XDG_DATA_HOME"] = str(workspace_data / "data")
os.environ["XDG_CONFIG_HOME"] = str(workspace_data / "config")
os.environ["XDG_CACHE_HOME"] = str(workspace_data / "cache")
os.environ["ARGOS_PACKAGE_DIR"] = str(workspace_data / "packages")


class Nllb200Translator:
    """
    CTranslate2 INT8 NLLB-200 translator when local NLLB model files are provided
    at backend/models/nllb-200 (or NLLB_MODEL_DIR).
    """

    FLORES_CODES = {
        "en": "eng_Latn",
        "ta": "tam_Taml",
        "hi": "hin_Deva",
        "te": "tel_Telu",
        "kn": "kan_Knda",
        "ja": "jpn_Jpan",
        "ko": "kor_Hang",
    }

    def __init__(self, model_dir=None):
        default_dir = Path(__file__).resolve().parent / "models" / "nllb-200"
        self.model_dir = Path(model_dir or os.environ.get("NLLB_MODEL_DIR", default_dir))
        self.translator = None
        self.sp = None
        self.available = False
        self._try_load()

    def _try_load(self):
        if not self.model_dir.exists():
            return
        try:
            import ctranslate2
            self.translator = ctranslate2.Translator(
                str(self.model_dir),
                device="cpu",
                compute_type="int8",
            )
            sp_model = self.model_dir / "sentencepiece.bpe.model"
            if sp_model.exists():
                try:
                    import sentencepiece as spm
                    self.sp = spm.SentencePieceProcessor(model_file=str(sp_model))
                except ImportError:
                    self.sp = None
            self.available = self.translator is not None and self.sp is not None
        except Exception:
            self.available = False

    def translate(self, text: str, src: str, tgt: str):
        if not self.available:
            return None
        src_flores = self.FLORES_CODES.get(src)
        tgt_flores = self.FLORES_CODES.get(tgt)
        if not src_flores or not tgt_flores:
            return None

        tokens = [src_flores] + self.sp.encode(text, out_type=str) + ["</s>"]
        results = self.translator.translate_batch(
            [tokens],
            target_prefix=[[tgt_flores]],
            beam_size=2,
        )
        out_tokens = results[0].hypotheses[0]
        if out_tokens and out_tokens[0] == tgt_flores:
            out_tokens = out_tokens[1:]
        return self.sp.decode(out_tokens).strip()


class TranslationEngine:
    """
    Interchangeable translation architecture supporting:
    - Tier 1: Local CTranslate2 NLLB-200 INT8 model (when weights exist on disk)
    - Tier 2: Argos Translate offline neural packages
    - Tier 3: Alternative cloud neural translation endpoint fallback
    - Tier 4: Curated offline phrase dictionary fallback
    """

    SUPPORTED_LANGUAGES = {
        "en": "English",
        "ta": "Tamil",
        "hi": "Hindi",
        "te": "Telugu",
        "kn": "Kannada",
        "ja": "Japanese",
        "ko": "Korean",
    }

    FALLBACK_DICT = {
        ("en", "ta"): {
            "hello": "வணக்கம்",
            "welcome": "நல்வரவு",
            "world": "உலகம்",
            "good morning": "காலை வணக்கம்",
            "thank you": "நன்றி",
            "yes": "ஆம்",
            "no": "இல்லை",
            "live captions": "நேரலை வசனங்கள்",
        },
        ("en", "hi"): {
            "hello": "नमस्ते",
            "welcome": "स्वागत है",
            "world": "दुनिया",
            "good morning": "शुभ प्रभात",
            "thank you": "धन्यवाद",
            "yes": "हाँ",
            "no": "नहीं",
            "live captions": "लाइव उपशीर्षक",
        },
        ("en", "te"): {
            "hello": "నమస్కారం",
            "thank you": "ధన్యవాదాలు",
        },
        ("en", "kn"): {
            "hello": "ನಮಸ್ಕಾರ",
            "thank you": "ಧನ್ಯವಾದಗಳು",
        },
        ("ja", "ta"): {
            "こんにちは": "வணக்கம்",
            "ありがとう": "நன்றி",
            "世界": "உலகம்",
            "素晴らしい": "அற்புதம்",
        },
        ("ja", "en"): {
            "こんにちは": "Hello",
            "ありがとう": "Thank you",
            "世界": "World",
            "素晴らしい": "Wonderful",
        },
    }

    def __init__(self, allow_cloud: bool = True):
        self.allow_cloud = allow_cloud
        self.nllb = Nllb200Translator()
        self._argos_available = False
        try:
            import argostranslate.translate  # noqa: F401
            self._argos_available = True
        except ImportError:
            self._argos_available = False

    def _translate_alternative_cloud(self, text: str, src: str, tgt: str):
        if not self.allow_cloud:
            return None
        try:
            url = (
                "https://translate.googleapis.com/translate_a/single"
                f"?client=gtx&sl={quote(src)}&tl={quote(tgt)}&dt=t&q={quote(text)}"
            )
            req = Request(url, headers={"User-Agent": "VerbLive/1.0"})
            with urlopen(req, timeout=2.5) as resp:
                data = json.loads(resp.read().decode("utf-8"))
            parts = [seg[0] for seg in data[0] if seg and seg[0]]
            out = "".join(parts).strip()
            return out if out and out != text else None
        except Exception:
            return None

    def translate(self, text: str, source_lang: str, target_lang: str) -> str:
        """
        Translate text from source_lang to target_lang.
        Tries NLLB-200 -> Argos Translate -> Alternative Cloud Neural -> Phrase fallback.
        """
        if not text or not text.strip():
            return ""

        src = (source_lang or "en").lower().split("-")[0]
        tgt = (target_lang or "en").lower().split("-")[0]

        if src == tgt:
            return text

        # 1. Try NLLB-200 INT8 first when available
        nllb_out = self.nllb.translate(text, src, tgt)
        if nllb_out and nllb_out != text:
            return nllb_out

        # 2. Try Argos Translate if available
        if self._argos_available:
            try:
                import argostranslate.translate
                translated = argostranslate.translate.translate(text, src, tgt)
                if translated and translated != text:
                    return translated
            except Exception:
                pass

        # 3. Try phrase dictionary fallback before external HTTP so known greetings stay 0ms
        pair = (src, tgt)
        cleaned = text.strip().lower()
        if pair in self.FALLBACK_DICT:
            if cleaned in self.FALLBACK_DICT[pair]:
                return self.FALLBACK_DICT[pair][cleaned]
            for phrase, translation in self.FALLBACK_DICT[pair].items():
                if phrase in cleaned:
                    return text.lower().replace(phrase, translation)

        # 4. Alternative cloud neural translation engine
        cloud_out = self._translate_alternative_cloud(text, src, tgt)
        if cloud_out:
            return cloud_out

        return text

    def format_subtitle(self, original_text: str, translated_text: str, mode: str) -> dict:
        """
        Format subtitle for the requested caption mode:
        mode: 'translation', 'both', 'original'
        """
        if mode == "original":
            return {
                "displayMode": "original",
                "original": original_text,
                "translated": "",
                "primaryText": original_text,
            }
        elif mode == "translation":
            return {
                "displayMode": "translation",
                "original": "",
                "translated": translated_text or original_text,
                "primaryText": translated_text or original_text,
            }
        else:  # 'both'
            return {
                "displayMode": "both",
                "original": original_text,
                "translated": translated_text or original_text,
                "primaryText": translated_text or original_text,
                "secondaryText": original_text,
            }
