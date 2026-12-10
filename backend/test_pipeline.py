import sys
import unittest
from pathlib import Path
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from backend.audio_capture import (
    FFmpegAudioPreprocessor,
    SileroVadFilter,
    WindowsAudioCapture,
)
from backend.desktop_overlay import (
    DARK_OVERLAY_THEME,
    LIGHT_OVERLAY_THEME,
    format_sync_timestamp,
)
from backend.server import OverlappingVadSegmenter, SubtitleSynchronizer
from backend.speech_engine import SpeechEngine
from backend.translation_engine import Nllb200Translator, TranslationEngine
from backend.tts_engine import TtsEngine


class TestLiveLingoPipeline(unittest.TestCase):

    def setUp(self):
        self.translation_engine = TranslationEngine(allow_cloud=False)

    def test_audio_capture_device_detection(self):
        capture = WindowsAudioCapture()
        try:
            device = capture.get_default_loopback_device()
            self.assertIsNotNone(device)
            self.assertIn("name", device)
            print(f"[TEST] Loopback device detected: {device['name']}")
        finally:
            capture.close()

    def test_ffmpeg_preprocessor_and_silero_vad(self):
        prep = FFmpegAudioPreprocessor(in_rate=48000, in_channels=2)
        self.assertIn(prep.active_denoiser, ("arnndn", "afftdn", "numpy"))

        # Feed stereo 48kHz PCM chunks (enough frames for filter flush)
        t = np.linspace(0, 0.2, 9600, endpoint=False)
        mono = (np.sin(2 * np.pi * 440 * t) * 8000).astype(np.int16)
        stereo = np.repeat(mono[:, None], 2, axis=1).reshape(-1)
        out = prep.process(stereo.tobytes())
        self.assertGreater(len(out), 0)
        self.assertEqual(out.dtype, np.int16)

        # Verify Silero VAD detects pure silence as non-speech
        vad = SileroVadFilter()
        silence = np.zeros(1024, dtype=np.int16)
        self.assertFalse(vad.is_speech(silence))

    def test_speech_engine_defaults_to_faster_whisper_medium_int8(self):
        engine = SpeechEngine()
        self.assertEqual(engine.model_size, "medium")
        self.assertEqual(engine.compute_type, "int8")

    def test_nllb_flores_codes_and_translation_pairs(self):
        self.assertEqual(Nllb200Translator.FLORES_CODES["en"], "eng_Latn")
        self.assertEqual(Nllb200Translator.FLORES_CODES["ta"], "tam_Taml")
        self.assertEqual(Nllb200Translator.FLORES_CODES["hi"], "hin_Deva")
        self.assertEqual(Nllb200Translator.FLORES_CODES["te"], "tel_Telu")
        self.assertEqual(Nllb200Translator.FLORES_CODES["kn"], "kan_Knda")
        self.assertEqual(Nllb200Translator.FLORES_CODES["ja"], "jpn_Jpan")
        self.assertEqual(Nllb200Translator.FLORES_CODES["ko"], "kor_Hang")

        self.assertIn("வணக்கம்", self.translation_engine.translate("hello", "en", "ta"))
        self.assertIn("नमस्ते", self.translation_engine.translate("hello", "en", "hi"))
        self.assertIn("నమస్కారం", self.translation_engine.translate("hello", "en", "te"))
        self.assertIn("ನಮಸ್ಕಾರ", self.translation_engine.translate("hello", "en", "kn"))
        self.assertEqual(
            self.translation_engine.translate("test phrase", "en", "en"),
            "test phrase",
        )

    def test_subtitle_modes_formatting(self):
        orig = self.translation_engine.format_subtitle("Original speech", "மொழிபெயர்ப்பு", "original")
        self.assertEqual(orig["displayMode"], "original")
        self.assertEqual(orig["primaryText"], "Original speech")

        trans = self.translation_engine.format_subtitle("Original speech", "மொழிபெயர்ப்பு", "translation")
        self.assertEqual(trans["displayMode"], "translation")
        self.assertEqual(trans["primaryText"], "மொழிபெயர்ப்பு")

        both = self.translation_engine.format_subtitle("Original speech", "மொழிபெயர்ப்பு", "both")
        self.assertEqual(both["displayMode"], "both")
        self.assertEqual(both["primaryText"], "மொழிபெயர்ப்பு")
        self.assertEqual(both["secondaryText"], "Original speech")

    def test_tts_engine_lifecycle(self):
        tts = TtsEngine()
        self.assertIn(tts.backend_name, ("pyttsx3", "windows-sapi", "none"))
        # Empty text never queues speech
        self.assertFalse(tts.speak("   ", "ta"))
        tts.stop()

    def test_overlapping_vad_segmenter_and_timestamps(self):
        seg = OverlappingVadSegmenter()
        # Feed 0.3s pre-roll silence + 3.0s continuous speech -> emits 2.5s chunk with 0.5s overlap retained
        silent_frame = np.zeros(1600, dtype=np.int16).tobytes()  # 0.1s @ 16kHz
        voiced_frame = (np.ones(8000, dtype=np.int16) * 2000).tobytes()  # 0.25s @ 16kHz

        offset = 0
        for _ in range(3):
            seg.feed(silent_frame, False, offset)
            offset += 1600
        for _ in range(12):  # 3.0s of voiced audio
            seg.feed(voiced_frame, True, offset)
            offset += 8000

        first = seg.pop_segment()
        self.assertIsNotNone(first)
        pcm1, off1 = first
        self.assertEqual(len(pcm1), OverlappingVadSegmenter.CHUNK_BYTES)
        self.assertAlmostEqual(off1, 0.0, places=2)

        # Feed hangover silence (0.4s+) to flush trailing overlapped tail
        for _ in range(5):
            seg.feed(silent_frame, False, offset)
            offset += 1600
        tail = seg.pop_segment()
        self.assertIsNotNone(tail)
        pcm2, off2 = tail
        self.assertGreater(len(pcm2), 0)
        self.assertAlmostEqual(off2, 2.0, places=2)

    def test_speech_engine_transcribe_with_timestamps(self):
        class _DummySeg:
            def __init__(self, text, start, end):
                self.text = text
                self.start = start
                self.end = end

        class _DummyInfo:
            language = "en"
            language_probability = 0.96

        class _DummyModel:
            def transcribe(self, audio, **kwargs):
                return ([_DummySeg("Hello world", 0.25, 1.40)], _DummyInfo())

        engine = SpeechEngine()
        engine.model = _DummyModel()
        pcm = (np.ones(16000, dtype=np.int16) * 1000).tobytes()
        res = engine.transcribe_with_timestamps(pcm, language="en", chunk_offset_sec=10.0)
        self.assertEqual(res["text"], "Hello world")
        self.assertAlmostEqual(res["start"], 10.25, places=2)
        self.assertAlmostEqual(res["end"], 11.40, places=2)
        self.assertEqual(len(res["segments"]), 1)

    def test_subtitle_synchronizer_and_overlay_themes(self):
        sync = SubtitleSynchronizer()
        p1 = sync.synchronize(
            original_text="Welcome to our live stream",
            translated_text="நேரலைக்கு நல்வரவு",
            start_sec=0.0,
            end_sec=2.5,
            source_lang="en",
            target_lang="ta",
            confidence=0.95,
            mode="both",
        )
        self.assertEqual(p1["sequence"], 1)
        self.assertGreaterEqual(p1["displayDurationMs"], 1500)

        deduped = sync.deduplicate_overlap("our live stream translation engine", start_sec=2.1)
        self.assertEqual(deduped, "translation engine")

        self.assertEqual(format_sync_timestamp(65.0, 68.0), "01:05-01:08")
        self.assertNotEqual(DARK_OVERLAY_THEME["card_bg"], LIGHT_OVERLAY_THEME["card_bg"])


if __name__ == "__main__":
    unittest.main()
