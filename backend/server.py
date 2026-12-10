import asyncio
import json
import queue
import re
import time
from typing import Dict, List, Optional
from fastapi import FastAPI, WebSocket, WebSocketDisconnect
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel

from .audio_capture import WindowsAudioCapture
from .speech_engine import SpeechEngine
from .translation_engine import TranslationEngine
from .tts_engine import TtsEngine


class OverlappingVadSegmenter:
    """
    Stages 3-4: Consumes continuous 16kHz mono PCM int16 frames tagged with VAD state,
    preserves a short pre-roll before speech onset, flushes naturally on silence pauses,
    and slices ongoing speech into small 2.5s overlapping segments (0.5s overlap).
    """

    SAMPLE_RATE = 16000
    BYTES_PER_SEC = SAMPLE_RATE * 2  # 32,000 bytes/sec
    CHUNK_BYTES = int(2.5 * BYTES_PER_SEC)  # 80,000 bytes (2.5s)
    OVERLAP_BYTES = int(0.5 * BYTES_PER_SEC)  # 16,000 bytes (0.5s)
    PRE_ROLL_BYTES = int(0.3 * BYTES_PER_SEC)  # 9,600 bytes (0.3s)
    MIN_FLUSH_BYTES = int(0.4 * BYTES_PER_SEC)  # 12,800 bytes (0.4s)
    HANGOVER_SILENCE_BYTES = int(0.4 * BYTES_PER_SEC)  # 12,800 bytes (0.4s)

    def __init__(self):
        self.pre_roll = bytearray()
        self.speech_buf = bytearray()
        self.speech_start_sample: Optional[int] = None
        self.silence_bytes_since_speech = 0
        self.in_speech = False
        self.ready_segments: "queue.Queue[tuple[bytes, float]]" = queue.Queue()

    def feed(self, pcm_bytes: bytes, is_speech: bool, start_sample_16k: int):
        if not pcm_bytes:
            return

        if is_speech:
            self.silence_bytes_since_speech = 0
            if not self.in_speech:
                self.in_speech = True
                pre_samples = len(self.pre_roll) // 2
                self.speech_start_sample = max(0, start_sample_16k - pre_samples)
                self.speech_buf = bytearray(self.pre_roll)
                self.pre_roll.clear()
            self.speech_buf.extend(pcm_bytes)

            while len(self.speech_buf) >= self.CHUNK_BYTES:
                chunk = bytes(self.speech_buf[:self.CHUNK_BYTES])
                offset_sec = (self.speech_start_sample or 0) / float(self.SAMPLE_RATE)
                self.ready_segments.put((chunk, offset_sec))

                keep_tail = self.speech_buf[self.CHUNK_BYTES - self.OVERLAP_BYTES:]
                advanced_samples = (self.CHUNK_BYTES - self.OVERLAP_BYTES) // 2
                self.speech_start_sample = (self.speech_start_sample or 0) + advanced_samples
                self.speech_buf = bytearray(keep_tail)
        else:
            if self.in_speech:
                self.speech_buf.extend(pcm_bytes)
                self.silence_bytes_since_speech += len(pcm_bytes)
                if self.silence_bytes_since_speech >= self.HANGOVER_SILENCE_BYTES:
                    if len(self.speech_buf) >= self.MIN_FLUSH_BYTES:
                        chunk = bytes(self.speech_buf)
                        offset_sec = (self.speech_start_sample or 0) / float(self.SAMPLE_RATE)
                        self.ready_segments.put((chunk, offset_sec))
                    self.speech_buf.clear()
                    self.speech_start_sample = None
                    self.silence_bytes_since_speech = 0
                    self.in_speech = False
            else:
                self.pre_roll.extend(pcm_bytes)
                if len(self.pre_roll) > self.PRE_ROLL_BYTES:
                    del self.pre_roll[:len(self.pre_roll) - self.PRE_ROLL_BYTES]

    def pop_segment(self) -> Optional[tuple[bytes, float]]:
        try:
            return self.ready_segments.get_nowait()
        except queue.Empty:
            return None


class SubtitleSynchronizer:
    """
    Stage 7: Aligns Whisper segment timestamps across overlapping windows,
    deduplicates overlap words, enforces monotonic sequence order, and computes
    synchronized floating-window display durations.
    """

    def __init__(self):
        self.sequence = 0
        self.last_committed_text = ""
        self.last_end_sec = -1.0

    def reset(self):
        self.sequence = 0
        self.last_committed_text = ""
        self.last_end_sec = -1.0

    @staticmethod
    def _norm_word(word: str) -> str:
        return re.sub(r"^\W+|\W+$", "", word.lower(), flags=re.UNICODE)

    def deduplicate_overlap(self, text: str, start_sec: float) -> str:
        cleaned = (text or "").strip()
        if not cleaned or not self.last_committed_text:
            return cleaned
        if start_sec > self.last_end_sec + 0.25:
            return cleaned

        if self._norm_word(cleaned) == self._norm_word(self.last_committed_text):
            return ""

        prev_words = [w for w in self.last_committed_text.split() if w]
        curr_words = [w for w in cleaned.split() if w]
        if len(prev_words) >= 2 and len(curr_words) >= 2:
            max_k = min(8, len(prev_words), len(curr_words))
            for k in range(max_k, 0, -1):
                if all(
                    self._norm_word(prev_words[-k + i])
                    and self._norm_word(prev_words[-k + i]) == self._norm_word(curr_words[i])
                    for i in range(k)
                ):
                    rem = " ".join(curr_words[k:]).strip()
                    return rem
        return cleaned

    def compute_display_duration_ms(self, text: str, start_sec: float, end_sec: float) -> int:
        span_ms = max(0, int((end_sec - start_sec) * 1000))
        read_ms = len((text or "").strip()) * 55
        return max(1500, min(6000, max(span_ms, read_ms)))

    def synchronize(
        self,
        original_text: str,
        translated_text: str,
        start_sec: float,
        end_sec: float,
        source_lang: str,
        target_lang: str,
        confidence: float,
        mode: str,
        segments: Optional[List[Dict]] = None,
        raw_original: Optional[str] = None,
    ) -> Optional[Dict]:
        orig = (original_text or "").strip()
        trans = (translated_text or "").strip()
        if not orig:
            return None

        self.sequence += 1
        self.last_committed_text = (raw_original or orig).strip()
        self.last_end_sec = max(self.last_end_sec, float(end_sec))
        hold_ms = self.compute_display_duration_ms(trans or orig, start_sec, end_sec)

        return {
            "type": "caption",
            "sequence": self.sequence,
            "original": orig,
            "translated": trans or orig,
            "sourceLanguage": source_lang,
            "targetLanguage": target_lang,
            "confidence": confidence,
            "startSec": round(float(start_sec), 3),
            "endSec": round(float(end_sec), 3),
            "displayDurationMs": hold_ms,
            "timestamp": time.time(),
            "segments": segments or [],
            "mode": mode,
        }


app = FastAPI(
    title="LiveLingo Backend",
    description="Real-time multilingual live captions & translation backend",
    version="1.0.0",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Global State
audio_capture: Optional[WindowsAudioCapture] = None
speech_engine = SpeechEngine(model_size="medium", device="cpu", compute_type="int8")
translation_engine = TranslationEngine()
tts_engine = TtsEngine()
segmenter = OverlappingVadSegmenter()
subtitle_synchronizer = SubtitleSynchronizer()

active_websockets: List[WebSocket] = []
is_session_active = False
current_source_lang = "auto"
current_target_lang = "ta"
current_caption_mode = "both"
current_enable_tts = False


class StartSessionRequest(BaseModel):
    sourceLanguage: str = "auto"
    targetLanguage: str = "ta"
    captionMode: str = "both"  # "translation", "both", "original"
    useMicrophone: bool = False
    enableTts: bool = False


class ThemeUpdateRequest(BaseModel):
    isDark: bool = True


@app.get("/api/status")
async def get_status():
    return {
        "isActive": is_session_active,
        "sourceLanguage": current_source_lang,
        "targetLanguage": current_target_lang,
        "captionMode": current_caption_mode,
        "enableTts": current_enable_tts,
        "connectedClients": len(active_websockets),
        "pipeline": {
            "capture": "Audio Playback / WASAPI Loopback -> 16 kHz Mono PCM",
            "preprocessing": "FFmpeg (PyAV highpass + afftdn/arnndn) + Silero VAD",
            "asr": f"Faster-Whisper {speech_engine.model_size} {speech_engine.compute_type.upper()} (Overlapping Segments + Timestamps)",
            "translation": "NLLB-200 / Argos / Neural Fallback",
            "synchronizer": "Timestamp Overlap Deduplication & Hold Pacing",
            "tts": tts_engine.backend_name,
        },
    }


@app.get("/api/languages")
async def get_languages():
    return {
        "supported": TranslationEngine.SUPPORTED_LANGUAGES,
    }


@app.post("/api/theme")
async def update_overlay_theme(req: ThemeUpdateRequest):
    await _broadcast({"type": "theme", "isDark": req.isDark})
    return {"status": "ok", "isDark": req.isDark}


@app.post("/api/session/start")
async def start_session(req: StartSessionRequest):
    global audio_capture, is_session_active, current_source_lang, current_target_lang, current_caption_mode, current_enable_tts, segmenter

    if is_session_active:
        return {"status": "already_running"}

    current_source_lang = req.sourceLanguage
    current_target_lang = req.targetLanguage
    current_caption_mode = req.captionMode
    current_enable_tts = req.enableTts
    segmenter = OverlappingVadSegmenter()
    subtitle_synchronizer.reset()

    def on_frame(pcm_bytes, is_speech, start_sample_16k):
        segmenter.feed(pcm_bytes, is_speech, start_sample_16k)

    audio_capture = WindowsAudioCapture(
        use_microphone=req.useMicrophone,
        on_audio_frame=on_frame,
    )
    audio_capture.start()
    is_session_active = True

    asyncio.create_task(_processing_loop())

    return {
        "status": "started",
        "sourceLanguage": current_source_lang,
        "targetLanguage": current_target_lang,
    }


@app.post("/api/session/stop")
async def stop_session():
    global audio_capture, is_session_active

    if not is_session_active:
        return {"status": "not_running"}

    is_session_active = False
    tts_engine.stop()
    if audio_capture:
        audio_capture.stop()
        audio_capture = None

    await _broadcast({
        "type": "status",
        "status": "stopped",
    })

    return {"status": "stopped"}


async def _processing_loop():
    """Stages 4-8: Transcribe overlapping VAD segments with Whisper timestamps, translate, synchronize, and emit."""
    global is_session_active

    while is_session_active:
        seg = segmenter.pop_segment()
        if seg is None:
            await asyncio.sleep(0.08)
            continue

        chunk, chunk_offset_sec = seg
        try:
            loop = asyncio.get_event_loop()
            asr_result = await loop.run_in_executor(
                None,
                speech_engine.transcribe_with_timestamps,
                chunk,
                current_source_lang if current_source_lang != "auto" else None,
                chunk_offset_sec,
            )

            raw_text = (asr_result.get("text") or "").strip()
            if not raw_text:
                continue

            detected_lang = asr_result.get("language", current_source_lang)
            conf = float(asr_result.get("confidence", 0.0) or 0.0)
            start_sec = float(asr_result.get("start", chunk_offset_sec))
            end_sec = float(asr_result.get("end", start_sec + 2.5))

            deduped_text = subtitle_synchronizer.deduplicate_overlap(raw_text, start_sec)
            if not deduped_text:
                continue

            src = detected_lang if current_source_lang == "auto" else current_source_lang
            translated = await loop.run_in_executor(
                None,
                translation_engine.translate,
                deduped_text,
                src,
                current_target_lang,
            )

            payload = subtitle_synchronizer.synchronize(
                original_text=deduped_text,
                translated_text=translated,
                start_sec=start_sec,
                end_sec=end_sec,
                source_lang=src,
                target_lang=current_target_lang,
                confidence=conf,
                mode=current_caption_mode,
                segments=asr_result.get("segments"),
                raw_original=raw_text,
            )
            if payload:
                await _broadcast(payload)
                if current_enable_tts and payload.get("translated"):
                    tts_engine.speak(payload["translated"], current_target_lang)

        except Exception as e:
            print(f"[ProcessingLoop] Error: {e}")


async def _broadcast(message: dict):
    global active_websockets
    dead_sockets = []
    text_data = json.dumps(message)

    for ws in active_websockets:
        try:
            await ws.send_text(text_data)
        except Exception:
            dead_sockets.append(ws)

    for ws in dead_sockets:
        if ws in active_websockets:
            active_websockets.remove(ws)


@app.websocket("/ws/live")
async def websocket_live_captions(websocket: WebSocket):
    await websocket.accept()
    active_websockets.append(websocket)
    try:
        await websocket.send_text(json.dumps({
            "type": "status",
            "status": "connected",
            "isActive": is_session_active,
        }))
        while True:
            data = await websocket.receive_text()
            cmd = json.loads(data)
            if cmd.get("action") == "stop":
                await stop_session()
            elif cmd.get("action") == "theme" and "isDark" in cmd:
                await _broadcast({"type": "theme", "isDark": bool(cmd["isDark"])})
    except WebSocketDisconnect:
        if websocket in active_websockets:
            active_websockets.remove(ws)
