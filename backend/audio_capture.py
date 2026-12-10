from pathlib import Path
import queue
import threading
import numpy as np
import pyaudiowpatch as pyaudio

try:
    import av
except ImportError:
    av = None

try:
    from faster_whisper.vad import get_vad_model
except ImportError:
    get_vad_model = None


class FFmpegAudioPreprocessor:
    """
    FFmpeg (PyAV libavfilter) 16 kHz mono audio preprocessor with high-pass,
    RNNoise (when .rnnn weights exist) or FFmpeg afftdn denoising, and resampling.
    """

    TARGET_RATE = 16000
    DEFAULT_RNNOISE_MODEL = (
        Path(__file__).resolve().parent / "models" / "rnnoise.rnnn"
    )

    def __init__(self, in_rate: int, in_channels: int, rnnoise_model_path=None):
        self.in_rate = int(in_rate)
        self.in_channels = max(1, int(in_channels))
        self.in_layout = "stereo" if self.in_channels >= 2 else "mono"
        self.graph = None
        self.src = None
        self.sink = None
        self.active_denoiser = "none"
        self._init_filter_graph(rnnoise_model_path)

    def _init_filter_graph(self, rnnoise_model_path=None):
        if av is None:
            return
        try:
            graph = av.filter.Graph()
            src = graph.add_abuffer(
                format="s16",
                sample_rate=self.in_rate,
                layout=self.in_layout,
                name="in",
            )
            highpass = graph.add("highpass", "f=80")

            model_path = Path(rnnoise_model_path) if rnnoise_model_path else self.DEFAULT_RNNOISE_MODEL
            available = av.filter.filters_available
            if model_path.exists() and "arnndn" in available:
                denoiser = graph.add("arnndn", f"m={model_path.as_posix()}")
                self.active_denoiser = "arnndn"
            elif "afftdn" in available:
                denoiser = graph.add("afftdn", "nf=-25")
                self.active_denoiser = "afftdn"
            else:
                denoiser = None

            fmt = graph.add(
                "aformat",
                "sample_rates=16000:channel_layouts=mono:sample_fmts=s16",
            )
            sink = graph.add("abuffersink")

            src.link_to(highpass)
            if denoiser is not None:
                highpass.link_to(denoiser)
                denoiser.link_to(fmt)
            else:
                highpass.link_to(fmt)
            fmt.link_to(sink)
            graph.configure()

            self.graph = graph
            self.src = src
            self.sink = sink
        except Exception as e:
            print(f"[AudioCapture] PyAV FFmpeg graph fallback to numpy resampler: {e}")
            self.graph = None
            self.active_denoiser = "numpy"

    def process(self, raw_pcm_bytes: bytes) -> np.ndarray:
        """Convert raw int16 interleaved PCM bytes to denoised 16 kHz mono int16 samples."""
        if not raw_pcm_bytes:
            return np.zeros(0, dtype=np.int16)

        if self.graph is not None:
            try:
                audio_np = np.frombuffer(raw_pcm_bytes, dtype=np.int16)
                frame = av.AudioFrame.from_ndarray(
                    audio_np.reshape(1, -1),
                    format="s16",
                    layout=self.in_layout,
                )
                frame.sample_rate = self.in_rate
                self.graph.push(frame)

                chunks = []
                while True:
                    try:
                        out_frame = self.sink.pull()
                        chunks.append(out_frame.to_ndarray().reshape(-1).astype(np.int16))
                    except Exception:
                        break
                if chunks:
                    return np.concatenate(chunks) if len(chunks) > 1 else chunks[0]
            except Exception:
                pass

        # Safe fallback resampler
        audio_np = np.frombuffer(raw_pcm_bytes, dtype=np.int16)
        if self.in_channels > 1:
            trimmed = (len(audio_np) // self.in_channels) * self.in_channels
            audio_np = (
                audio_np[:trimmed]
                .reshape(-1, self.in_channels)
                .mean(axis=1)
                .astype(np.int16)
            )
        if self.in_rate != self.TARGET_RATE and len(audio_np) > 0:
            indices = np.round(
                np.arange(0, len(audio_np), self.in_rate / self.TARGET_RATE)
            ).astype(int)
            indices = indices[indices < len(audio_np)]
            return audio_np[indices]
        return audio_np


class SileroVadFilter:
    """
    Silero Neural VAD gate for 16 kHz mono audio (512-sample windows).
    """

    WINDOW_SAMPLES = 512

    def __init__(self, threshold: float = 0.45):
        self.threshold = threshold
        self._vad_model = None
        self._load_attempted = False
        self._pending = np.zeros(0, dtype=np.float32)

    def _ensure_model(self):
        if self._load_attempted:
            return
        self._load_attempted = True
        if get_vad_model is not None:
            try:
                self._vad_model = get_vad_model()
            except Exception as e:
                print(f"[SileroVAD] Falling back to RMS gate: {e}")
                self._vad_model = None

    def is_speech(self, pcm_int16: np.ndarray) -> bool:
        if len(pcm_int16) == 0:
            return False

        self._ensure_model()
        floats = pcm_int16.astype(np.float32) / 32768.0
        if self._vad_model is not None:
            try:
                buf = (
                    np.concatenate([self._pending, floats])
                    if len(self._pending) > 0
                    else floats
                )
                usable = (len(buf) // self.WINDOW_SAMPLES) * self.WINDOW_SAMPLES
                if usable > 0:
                    self._pending = buf[usable:]
                    probs = self._vad_model(buf[:usable], self.WINDOW_SAMPLES)
                    if len(probs) > 0:
                        return bool(float(np.max(probs)) >= self.threshold)
                else:
                    self._pending = buf
                    return False
            except Exception:
                pass

        energy = float(np.abs(pcm_int16.astype(np.float32)).mean())
        return energy > 120.0


class WindowsAudioCapture:
    """
    Captures system audio via WASAPI Loopback on Windows, or device microphone.
    Runs FFmpeg denoising/resampling + Silero VAD to emit clean 16 kHz Mono PCM.
    """

    SAMPLE_RATE = 16000
    CHANNELS = 1
    CHUNK_SIZE = 1024

    def __init__(self, use_microphone=False, on_audio_chunk=None, on_audio_frame=None):
        self.use_microphone = use_microphone
        self.on_audio_chunk = on_audio_chunk
        self.on_audio_frame = on_audio_frame
        self.p = pyaudio.PyAudio()
        self.stream = None
        self.is_running = False
        self.audio_queue = queue.Queue()
        self._thread = None
        self.preprocessor = None
        self.vad = SileroVadFilter()
        self.sample_offset_16k = 0

    def get_default_loopback_device(self):
        """Find default WASAPI loopback speaker device."""
        wasapi_info = self.p.get_host_api_info_by_type(pyaudio.paWASAPI)
        default_speakers = self.p.get_device_info_by_index(wasapi_info["defaultOutputDevice"])

        if not default_speakers.get("isLoopbackDevice", False):
            for loopback in self.p.get_loopback_device_info_generator():
                if default_speakers["name"] in loopback["name"]:
                    return loopback
            for loopback in self.p.get_loopback_device_info_generator():
                return loopback
        return default_speakers

    def get_default_mic_device(self):
        """Find default input microphone device."""
        return self.p.get_default_input_device_info()

    def start(self):
        if self.is_running:
            return

        self.is_running = True

        if self.use_microphone:
            device = self.get_default_mic_device()
            in_rate = int(device["defaultSampleRate"])
            in_channels = int(device["maxInputChannels"])
            device_index = device["index"]
            is_loopback = False
        else:
            device = self.get_default_loopback_device()
            in_rate = int(device["defaultSampleRate"])
            in_channels = int(device["maxInputChannels"])
            device_index = device["index"]
            is_loopback = True

        self.preprocessor = FFmpegAudioPreprocessor(in_rate, in_channels)
        print(
            f"[AudioCapture] Using device: {device['name']} "
            f"({in_rate}Hz, {in_channels}ch, loopback={is_loopback}, "
            f"denoiser={self.preprocessor.active_denoiser})"
        )

        self.stream = self.p.open(
            format=pyaudio.paInt16,
            channels=in_channels,
            rate=in_rate,
            input=True,
            input_device_index=device_index,
            frames_per_buffer=self.CHUNK_SIZE,
        )

        self._thread = threading.Thread(
            target=self._capture_loop,
            args=(in_rate, in_channels),
            daemon=True,
        )
        self._thread.start()

    def _capture_loop(self, in_rate, in_channels):
        if self.preprocessor is None:
            self.preprocessor = FFmpegAudioPreprocessor(in_rate, in_channels)
        self.sample_offset_16k = 0

        while self.is_running:
            try:
                raw_data = self.stream.read(self.CHUNK_SIZE, exception_on_overflow=False)
                audio_16k = self.preprocessor.process(raw_data)
                if len(audio_16k) == 0:
                    continue

                chunk_start_sample = self.sample_offset_16k
                self.sample_offset_16k += len(audio_16k)
                is_speech = self.vad.is_speech(audio_16k)
                pcm_16k = audio_16k.tobytes()

                if self.on_audio_frame:
                    self.on_audio_frame(pcm_16k, is_speech, chunk_start_sample)
                if self.on_audio_chunk:
                    self.on_audio_chunk(pcm_16k, is_speech)

                self.audio_queue.put((pcm_16k, is_speech))

            except Exception as e:
                if self.is_running:
                    print(f"[AudioCapture] Read error: {e}")
                break

    def stop(self):
        self.is_running = False
        if self.stream:
            try:
                self.stream.stop_stream()
                self.stream.close()
            except Exception:
                pass
            self.stream = None

        if self._thread and self._thread.is_alive():
            self._thread.join(timeout=1.0)
            self._thread = None

    def close(self):
        self.stop()
        self.p.terminate()
