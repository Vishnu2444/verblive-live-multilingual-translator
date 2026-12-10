import base64
import platform
import queue
import subprocess
import threading


class TtsEngine:
    """
    Non-blocking Text-to-Speech engine for speaking translated captions aloud.
    Uses pyttsx3 when available, falling back to native OS speech synthesis on Windows.
    """

    def __init__(self):
        self._queue: "queue.Queue[tuple[str, str] | None]" = queue.Queue(maxsize=4)
        self._last_spoken = ""
        self._pyttsx3 = None
        self._worker = None
        self._running = False
        try:
            import pyttsx3  # noqa: F401
            self._pyttsx3 = pyttsx3
        except ImportError:
            self._pyttsx3 = None

    @property
    def backend_name(self) -> str:
        if self._pyttsx3 is not None:
            return "pyttsx3"
        if platform.system() == "Windows":
            return "windows-sapi"
        return "none"

    def is_available(self) -> bool:
        return self.backend_name != "none"

    def _ensure_worker(self):
        if self._worker is not None and self._worker.is_alive():
            return
        self._running = True
        self._worker = threading.Thread(target=self._run_loop, daemon=True)
        self._worker.start()

    def _speak_blocking(self, text: str, lang_code: str):
        if self._pyttsx3 is not None:
            engine = self._pyttsx3.init()
            engine.setProperty("rate", 175)
            engine.say(text)
            engine.runAndWait()
            return

        if platform.system() == "Windows":
            b64 = base64.b64encode(text.encode("utf-8")).decode("ascii")
            script = (
                "Add-Type -AssemblyName System.Speech; "
                "$s = New-Object System.Speech.Synthesis.SpeechSynthesizer; "
                "$s.Rate = 1; "
                f"$t = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String('{b64}')); "
                "$s.Speak($t);"
            )
            subprocess.run(
                ["powershell", "-NoProfile", "-NonInteractive", "-Command", script],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=15,
            )

    def _run_loop(self):
        while self._running:
            item = self._queue.get()
            if item is None:
                break
            text, lang = item
            try:
                self._speak_blocking(text, lang)
            except Exception as e:
                print(f"[TTS] Speak skipped: {e}")

    def speak(self, text: str, language: str = "en") -> bool:
        clean = (text or "").strip()
        if not clean or clean == self._last_spoken or not self.is_available():
            return False
        self._last_spoken = clean
        self._ensure_worker()
        # Drop oldest pending utterance to stay real-time
        while self._queue.full():
            try:
                self._queue.get_nowait()
            except queue.Empty:
                break
        try:
            self._queue.put_nowait((clean, language))
            return True
        except queue.Full:
            return False

    def stop(self):
        self._running = False
        self._last_spoken = ""
        while not self._queue.empty():
            try:
                self._queue.get_nowait()
            except queue.Empty:
                break
        if self._worker is not None:
            try:
                self._queue.put_nowait(None)
            except queue.Full:
                pass
