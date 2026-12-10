import io
import time
import numpy as np
from faster_whisper import WhisperModel

class SpeechEngine:
    """
    On-device CPU-quantized speech recognition using Faster-Whisper Medium INT8.
    Defaults to medium model with INT8 quantization + Silero VAD for high accuracy.
    """

    def __init__(self, model_size="medium", device="cpu", compute_type="int8"):
        self.model_size = model_size
        self.device = device
        self.compute_type = compute_type
        self.model = None

    def load_model(self):
        if self.model is None:
            print(f"[SpeechEngine] Loading {self.model_size} model on {self.device} (compute_type={self.compute_type})...")
            start = time.time()
            self.model = WhisperModel(
                self.model_size,
                device=self.device,
                compute_type=self.compute_type,
            )
            print(f"[SpeechEngine] Model loaded in {time.time() - start:.2f}s")

    def transcribe_with_timestamps(self, audio_bytes, language=None, chunk_offset_sec=0.0):
        """
        Stage 5: Transcribe 16kHz Mono 16-bit PCM audio and return recognized text
        paired with media-relative timestamps from Faster-Whisper segments.
        """
        self.load_model()

        audio_int16 = np.frombuffer(audio_bytes, dtype=np.int16)
        if len(audio_int16) == 0:
            return {
                "text": "",
                "segments": [],
                "start": float(chunk_offset_sec),
                "end": float(chunk_offset_sec),
                "language": language or "auto",
                "confidence": 0.0,
            }

        audio_float32 = audio_int16.astype(np.float32) / 32768.0
        duration_sec = len(audio_float32) / 16000.0
        target_lang = language if (language and language != "auto") else None

        try:
            segments, info = self.model.transcribe(
                audio_float32,
                language=target_lang,
                beam_size=1,
                vad_filter=True,
                vad_parameters=dict(min_silence_duration_ms=350),
                word_timestamps=True,
            )
        except TypeError:
            segments, info = self.model.transcribe(
                audio_float32,
                language=target_lang,
                beam_size=1,
                vad_filter=True,
                vad_parameters=dict(min_silence_duration_ms=350),
            )

        timed_segments = []
        texts = []
        for segment in segments:
            seg_text = (getattr(segment, "text", "") or "").strip()
            if not seg_text:
                continue
            seg_start = float(getattr(segment, "start", 0.0) or 0.0)
            seg_end = float(getattr(segment, "end", seg_start) or seg_start)
            abs_start = round(float(chunk_offset_sec) + max(0.0, seg_start), 3)
            abs_end = round(float(chunk_offset_sec) + max(seg_start, seg_end), 3)
            timed_segments.append({
                "text": seg_text,
                "start": abs_start,
                "end": abs_end,
            })
            texts.append(seg_text)

        full_text = " ".join(texts).strip()
        detected_lang = getattr(info, "language", None) or language or "auto"
        confidence = float(getattr(info, "language_probability", 0.0) or 0.0)
        overall_start = timed_segments[0]["start"] if timed_segments else round(float(chunk_offset_sec), 3)
        overall_end = (
            timed_segments[-1]["end"]
            if timed_segments
            else round(float(chunk_offset_sec) + duration_sec, 3)
        )

        return {
            "text": full_text,
            "segments": timed_segments,
            "start": overall_start,
            "end": overall_end,
            "language": detected_lang,
            "confidence": confidence,
        }

    def transcribe(self, audio_bytes, language=None):
        """
        Transcribe a chunk of 16kHz Mono 16-bit PCM audio.
        Returns: (text, detected_language, confidence)
        """
        res = self.transcribe_with_timestamps(audio_bytes, language=language)
        return res["text"], res["language"], res["confidence"]

