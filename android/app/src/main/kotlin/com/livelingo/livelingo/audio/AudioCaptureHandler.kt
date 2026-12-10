package com.livelingo.livelingo.audio

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioPlaybackCaptureConfiguration
import android.media.AudioRecord
import android.media.MediaRecorder
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import com.livelingo.livelingo.speech.SpeechRecognitionHandler
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.sin
import kotlin.math.sqrt
import kotlin.math.tanh

/**
 * Non-intrusive Audio Capture Handler for VerbLive.
 * Captures internal system playback or microphone audio without requesting Audio Focus,
 * ensuring media players (YouTube, MX Player, VLC) play continuously with zero interruption.
 */
class AudioCaptureHandler(
    private val activity: Activity,
    private val channel: MethodChannel
) : MethodChannel.MethodCallHandler {

    companion object {
        private const val TAG = "AudioCaptureHandler"
        private const val SAMPLE_RATE = 16000
        private const val CHANNEL_CONFIG = AudioFormat.CHANNEL_IN_MONO
        private const val AUDIO_FORMAT = AudioFormat.ENCODING_PCM_16BIT
        private const val BUFFER_SIZE_FACTOR = 3
    }

    private var speechRecognitionHandler: SpeechRecognitionHandler? = null
    private var mediaProjection: MediaProjection? = null
    private var audioRecord: AudioRecord? = null
    @Volatile
    private var isCapturing = false
    @Volatile
    private var isStoppingCapture = false
    private val captureLock = Any()
    private var captureThread: Thread? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    // Pending result for async permission flow
    private var pendingResult: MethodChannel.Result? = null
    private var pendingCaptureMode: String? = null

    fun setSpeechRecognitionHandler(handler: SpeechRecognitionHandler) {
        this.speechRecognitionHandler = handler
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "startSystemCapture" -> startSystemCapture(result)
            "startMicCapture" -> startMicCapture(result)
            "stopCapture" -> stopCapture(result)
            "requestMediaProjection" -> requestMediaProjection(result)
            else -> result.notImplemented()
        }
    }

    private fun requestMediaProjection(result: MethodChannel.Result) {
        val projectionManager = activity.getSystemService(Context.MEDIA_PROJECTION_SERVICE)
                as MediaProjectionManager
        pendingResult = result
        pendingCaptureMode = "projection"
        activity.startActivityForResult(
            projectionManager.createScreenCaptureIntent(),
            com.livelingo.livelingo.MainActivity.MEDIA_PROJECTION_REQUEST_CODE
        )
    }

    private fun startSystemCapture(result: MethodChannel.Result) {
        if (isCapturing) {
            result.error("ALREADY_CAPTURING", "Audio capture is already active", null)
            return
        }

        // On Android 14+, MediaProjection tokens are single-use and require an active foreground service.
        // Always ensure a clean fresh projection if the foreground service is not active or projection is null.
        if (mediaProjection != null && !AudioCaptureService.isSystemForegroundActive) {
            try {
                mediaProjection?.stop()
            } catch (_: Exception) {}
            mediaProjection = null
        }

        if (mediaProjection == null) {
            val projectionManager = activity.getSystemService(Context.MEDIA_PROJECTION_SERVICE)
                    as MediaProjectionManager
            pendingResult = result
            pendingCaptureMode = "system"
            activity.startActivityForResult(
                projectionManager.createScreenCaptureIntent(),
                com.livelingo.livelingo.MainActivity.MEDIA_PROJECTION_REQUEST_CODE
            )
            return
        }

        try {
            startSystemAudioCapture()
            result.success(true)
        } catch (e: Exception) {
            Log.e(TAG, "Failed to start system capture", e)
            try {
                mediaProjection?.stop()
            } catch (_: Exception) {}
            mediaProjection = null
            AudioCaptureService.stopService(activity)
            result.error("CAPTURE_FAILED", e.message, null)
        }
    }

    private fun startSystemAudioCapture() {
        val projection = mediaProjection
            ?: throw IllegalStateException("MediaProjection not available")

        val builder = AudioPlaybackCaptureConfiguration.Builder(projection)
        try {
            builder.addMatchingUsage(AudioAttributes.USAGE_MEDIA)
        } catch (e: Exception) {
            Log.w(TAG, "addMatchingUsage USAGE_MEDIA failed", e)
        }
        try {
            builder.addMatchingUsage(AudioAttributes.USAGE_GAME)
        } catch (e: Exception) {
            Log.w(TAG, "addMatchingUsage USAGE_GAME failed", e)
        }
        try {
            builder.addMatchingUsage(AudioAttributes.USAGE_UNKNOWN)
        } catch (e: Exception) {
            Log.w(TAG, "addMatchingUsage USAGE_UNKNOWN failed", e)
        }
        try {
            builder.addMatchingUsage(AudioAttributes.USAGE_ASSISTANT)
        } catch (e: Exception) {
            // Optional API usage
        }
        try {
            builder.excludeUid(android.os.Process.myUid())
        } catch (e: Exception) {
            Log.w(TAG, "excludeUid self failed", e)
        }
        val captureConfig = builder.build()

        val audioManager = activity.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
        val nativeRate = audioManager
            ?.getProperty(AudioManager.PROPERTY_OUTPUT_SAMPLE_RATE)
            ?.toIntOrNull()
            ?.takeIf { it in intArrayOf(16000, 24000, 32000, 44100, 48000, 96000) }

        val candidateList = mutableListOf<Pair<Int, Int>>()
        if (nativeRate != null) {
            candidateList.add(Pair(nativeRate, AudioFormat.CHANNEL_IN_STEREO))
            candidateList.add(Pair(nativeRate, AudioFormat.CHANNEL_IN_MONO))
        }
        val defaults = listOf(
            Pair(48000, AudioFormat.CHANNEL_IN_STEREO),
            Pair(48000, AudioFormat.CHANNEL_IN_MONO),
            Pair(44100, AudioFormat.CHANNEL_IN_STEREO),
            Pair(44100, AudioFormat.CHANNEL_IN_MONO),
            Pair(16000, AudioFormat.CHANNEL_IN_MONO)
        )
        for (d in defaults) {
            if (!candidateList.contains(d)) {
                candidateList.add(d)
            }
        }
        val candidates = candidateList.toTypedArray()

        var record: AudioRecord? = null
        var selectedRate = 48000
        var selectedChannelConfig = AudioFormat.CHANNEL_IN_STEREO
        var selectedBufferSize = 4096

        for (candidate in candidates) {
            val rate = candidate.first
            val chConfig = candidate.second
            try {
                val minBuf = AudioRecord.getMinBufferSize(rate, chConfig, AUDIO_FORMAT)
                if (minBuf <= 0) continue
                val rawBufSize = (minBuf * BUFFER_SIZE_FACTOR).coerceAtLeast(16384)
                // Align buffer size cleanly to stereo/48kHz frame boundaries (12 bytes = 1 stereo 48k triplet -> 16k frame)
                val align = if (chConfig == AudioFormat.CHANNEL_IN_STEREO) 12 else 6
                val bufSize = ((rawBufSize + align - 1) / align) * align

                val audioFormat = AudioFormat.Builder()
                    .setEncoding(AUDIO_FORMAT)
                    .setSampleRate(rate)
                    .setChannelMask(chConfig)
                    .build()

                val rec = AudioRecord.Builder()
                    .setAudioPlaybackCaptureConfig(captureConfig)
                    .setAudioFormat(audioFormat)
                    .setBufferSizeInBytes(bufSize)
                    .build()

                if (rec.state == AudioRecord.STATE_INITIALIZED) {
                    record = rec
                    selectedRate = rate
                    selectedChannelConfig = chConfig
                    selectedBufferSize = bufSize
                    Log.d(TAG, "AudioPlaybackCapture initialized successfully at $rate Hz, channelConfig: $chConfig")
                    break
                } else {
                    rec.release()
                }
            } catch (e: Exception) {
                Log.w(TAG, "Failed candidate capture config ($rate, $chConfig): ${e.message}")
            }
        }

        if (record == null || record.state != AudioRecord.STATE_INITIALIZED) {
            throw IllegalStateException("AudioRecord failed to initialize for system capture with any candidate config")
        }

        audioRecord = record
        val isStereo = selectedChannelConfig == AudioFormat.CHANNEL_IN_STEREO
        startCaptureLoop(selectedBufferSize, selectedRate, isStereo)
        notifyStatus("capturing")
    }

    private fun startMicCapture(result: MethodChannel.Result) {
        if (isCapturing) {
            result.success(true)
            return
        }

        try {
            AudioCaptureService.startService(activity, "mic")
            isCapturing = true
            notifyStatus("capturing")
            result.success(true)
        } catch (e: Exception) {
            Log.e(TAG, "Failed to start mic capture service", e)
            result.error("CAPTURE_FAILED", e.message, null)
        }
    }

    private fun startMicAudioCapture() {
        val minBufferSize = AudioRecord.getMinBufferSize(SAMPLE_RATE, CHANNEL_CONFIG, AUDIO_FORMAT)
        val bufferSize = (minBufferSize * BUFFER_SIZE_FACTOR).coerceAtLeast(4096)

        // Try VOICE_RECOGNITION first: tuned for human speech and does NOT claim exclusive Audio Focus!
        // This ensures background media (YouTube, local video players) continues playing at 100% volume.
        try {
            audioRecord = AudioRecord(
                MediaRecorder.AudioSource.VOICE_RECOGNITION,
                SAMPLE_RATE,
                CHANNEL_CONFIG,
                AUDIO_FORMAT,
                bufferSize
            )
        } catch (e: Exception) {
            Log.w(TAG, "VOICE_RECOGNITION source unavailable, falling back to MIC", e)
        }

        if (audioRecord == null || audioRecord?.state != AudioRecord.STATE_INITIALIZED) {
            audioRecord = AudioRecord(
                MediaRecorder.AudioSource.MIC,
                SAMPLE_RATE,
                CHANNEL_CONFIG,
                AUDIO_FORMAT,
                bufferSize
            )
        }

        if (audioRecord?.state != AudioRecord.STATE_INITIALIZED) {
            throw IllegalStateException("AudioRecord failed to initialize for microphone")
        }

        startCaptureLoop(bufferSize, SAMPLE_RATE, false)
        notifyStatus("capturing")
    }

    // 1st-order Float32 DC-blocking high-pass filter (~15 Hz cutoff)
    private var dcXPrev = 0f
    private var dcYPrev = 0f

    // Stateful FIR & resampler carry-over across consecutive audio reads (zero phase slip)
    private val firRadius = 16
    private val firKernel: FloatArray = FloatArray(33).apply {
        val m = 32.0
        val fc = 7200.0 / 48000.0
        var sum = 0.0
        val raw = DoubleArray(33)
        for (n in 0 until 33) {
            val k = n - m / 2.0
            val sinc = if (k == 0.0) 2.0 * fc else sin(2.0 * PI * fc * k) / (PI * k)
            val win = 0.42 - 0.5 * cos(2.0 * PI * n / m) + 0.08 * cos(4.0 * PI * n / m)
            raw[n] = sinc * win
            sum += raw[n]
        }
        for (n in 0 until 33) {
            this[n] = (raw[n] / sum).toFloat()
        }
    }
    private val firCarry = FloatArray(64)
    private var firCarryCount = firRadius // initialized with 16 zero-context samples

    private val generalCarry = FloatArray(32)
    private var generalCarryCount = 6 // 6 zero-context samples for windowed-sinc interpolation
    private var generalPhase = 6.0

    private var playbackGain = 1.0f

    private fun resetAudioFilters() {
        dcXPrev = 0f
        dcYPrev = 0f
        firCarry.fill(0f)
        firCarryCount = firRadius
        generalCarry.fill(0f)
        generalCarryCount = 6
        generalPhase = 6.0
        playbackGain = 1.0f
    }

    private fun applyDcBlockerFloat(sample: Float): Float {
        val y = sample - dcXPrev + 0.995f * dcYPrev
        dcXPrev = sample
        dcYPrev = y
        return y
    }

    /**
     * Converts raw PCM16 captured frames directly to clean anti-aliased 16kHz Mono Float32
     * with zero intermediate Short quantization steps or boundary phase slips.
     */
    private fun processToMono16kFloat(input: ByteArray, bytesRead: Int, inRate: Int, isStereo: Boolean): FloatArray {
        val channels = if (isStereo) 2 else 1
        val frameBytes = channels * 2
        val usableBytes = bytesRead - (bytesRead % frameBytes)
        if (usableBytes <= 0) return FloatArray(0)

        val shortBuf = ByteBuffer.wrap(input, 0, usableBytes).order(ByteOrder.LITTLE_ENDIAN).asShortBuffer()
        val totalInputFrames = shortBuf.remaining() / channels
        if (totalInputFrames <= 0) return FloatArray(0)

        val monoFloat = FloatArray(totalInputFrames)
        if (isStereo) {
            val scale = 0.5f / 32768.0f
            for (i in 0 until totalInputFrames) {
                val left = shortBuf.get(i * 2).toFloat()
                val right = shortBuf.get(i * 2 + 1).toFloat()
                monoFloat[i] = applyDcBlockerFloat((left + right) * scale)
            }
        } else {
            val scale = 1.0f / 32768.0f
            for (i in 0 until totalInputFrames) {
                monoFloat[i] = applyDcBlockerFloat(shortBuf.get(i).toFloat() * scale)
            }
        }

        if (inRate == 16000) {
            return monoFloat
        }

        if (inRate == 48000) {
            // 33-tap Blackman windowed-sinc anti-aliasing filter (flat passband to 6kHz, >75dB rejection @ 9kHz+)
            val totalWorkLen = firCarryCount + totalInputFrames
            val work = FloatArray(totalWorkLen)
            System.arraycopy(firCarry, 0, work, 0, firCarryCount)
            System.arraycopy(monoFloat, 0, work, firCarryCount, totalInputFrames)

            val maxOut = ((totalWorkLen - firRadius - firRadius + 2) / 3).coerceAtLeast(0)
            val out = FloatArray(maxOut)
            var outIdx = 0
            var pos = firRadius

            while (pos + firRadius < totalWorkLen && outIdx < maxOut) {
                var acc = 0f
                val base = pos - firRadius
                for (t in 0 until 33) {
                    acc += work[base + t] * firKernel[t]
                }
                out[outIdx++] = acc
                pos += 3
            }

            val keepStart = (pos - firRadius).coerceIn(0, totalWorkLen)
            val newCarry = (totalWorkLen - keepStart).coerceAtMost(firCarry.size)
            System.arraycopy(work, keepStart, firCarry, 0, newCarry)
            firCarryCount = newCarry

            return if (outIdx == out.size) out else out.copyOf(outIdx)
        }

        // Stateful 12-tap Blackman windowed-sinc resampler for 44.1kHz, 96kHz, or other native HAL rates
        val totalWorkLen = generalCarryCount + totalInputFrames
        val work = FloatArray(totalWorkLen)
        System.arraycopy(generalCarry, 0, work, 0, generalCarryCount)
        System.arraycopy(monoFloat, 0, work, generalCarryCount, totalInputFrames)

        val step = inRate.toDouble() / 16000.0
        val fc = minOf(0.45, 7200.0 / inRate.toDouble())
        val maxOut = (((totalWorkLen - generalPhase) / step) + 2).toInt().coerceAtLeast(0)
        val out = FloatArray(maxOut)
        var outIdx = 0
        var inPos = generalPhase

        while (inPos + 7.0 < totalWorkLen && outIdx < maxOut) {
            val base = inPos.toInt()
            var acc = 0.0
            var wSum = 0.0
            for (k in -5..6) {
                val dx = inPos - (base + k)
                val sinc = if (abs(dx) < 1e-6) 2.0 * fc else sin(2.0 * PI * fc * dx) / (PI * dx)
                val nNorm = (dx + 6.0) / 12.0
                val win = 0.42 - 0.5 * cos(2.0 * PI * nNorm) + 0.08 * cos(4.0 * PI * nNorm)
                val w = sinc * win
                acc += work[base + k] * w
                wSum += w
            }
            out[outIdx++] = if (wSum > 1e-6) (acc / wSum).toFloat() else work[base]
            inPos += step
        }

        val keepStart = (inPos.toInt() - 6).coerceIn(0, totalWorkLen)
        val newCarry = (totalWorkLen - keepStart).coerceAtMost(generalCarry.size)
        System.arraycopy(work, keepStart, generalCarry, 0, newCarry)
        generalCarryCount = newCarry
        generalPhase = (inPos - keepStart).coerceAtLeast(6.0)

        return if (outIdx == out.size) out else out.copyOf(outIdx)
    }

    /**
     * Applies wide-dynamic-range noise-gated RMS leveling with soft peak protection:
     * - Leaves digital silence / ultra-low noise floor (rms <= 0.0018f) unamplified so
     *   Silero VAD never false-triggers on quiet hum.
     * - Smoothly lifts quiet media dialogue (e.g. 20-40% phone volume) toward ~0.10f RMS (up to 7.5x)
     *   for crisp Silero VAD detection and high-precision ASR frontend conditioning.
     * - Fast peak-protection decay prevents sudden explosions/music bursts from clipping vocals.
     */
    private fun applyNoiseGatedGain(samples: FloatArray): FloatArray {
        if (samples.isEmpty()) return samples

        var sumSq = 0.0
        var peak = 0f
        for (s in samples) {
            sumSq += s * s
            val a = abs(s)
            if (a > peak) peak = a
        }
        val rms = sqrt(sumSq / samples.size).toFloat()

        if (rms > 0.0018f && peak > 0.006f) {
            val targetRmsGain = (0.10f / rms).coerceIn(0.65f, 7.5f)
            val safePeakGain = (0.85f / peak).coerceAtMost(7.5f)
            val desiredGain = minOf(targetRmsGain, safePeakGain).coerceIn(0.5f, 7.5f)
            val alpha = if (desiredGain < playbackGain) 0.55f else 0.14f
            playbackGain = playbackGain * (1.0f - alpha) + desiredGain * alpha
        } else {
            // Digital silence / background noise floor: decay gently toward unity 1.0x
            playbackGain = playbackGain * 0.90f + 1.0f * 0.10f
        }

        val g = playbackGain
        val out = FloatArray(samples.size)
        for (i in samples.indices) {
            val v = samples[i] * g
            out[i] = if (abs(v) > 0.90f) tanh(v.toDouble()).toFloat() else v
        }
        return out
    }

    private fun floatToPcm16Bytes(samples: FloatArray): ByteArray {
        val out = ByteArray(samples.size * 2)
        val buf = ByteBuffer.wrap(out).order(ByteOrder.LITTLE_ENDIAN).asShortBuffer()
        for (i in samples.indices) {
            val s = (samples[i] * 32767.0f).toInt().coerceIn(-32768, 32767).toShort()
            buf.put(i, s)
        }
        return out
    }

    private fun startCaptureLoop(bufferSize: Int, sampleRate: Int, isStereo: Boolean) {
        resetAudioFilters()
        val rec = audioRecord ?: throw IllegalStateException("AudioRecord is null")
        rec.startRecording()
        if (rec.recordingState != AudioRecord.RECORDSTATE_RECORDING) {
            throw IllegalStateException("AudioRecord failed to enter RECORDSTATE_RECORDING")
        }
        isCapturing = true

        // Read in ~32ms chunks (matching Silero VAD 512-sample @ 16kHz window cadence)
        // while keeping the underlying AudioRecord ring buffer large to avoid drops.
        val frameBytes = if (isStereo) 4 else 2
        val targetReadBytes = ((sampleRate * frameBytes) / 31)
        val alignedReadBytes = ((targetReadBytes / frameBytes) * frameBytes).coerceIn(1024, bufferSize)

        captureThread = Thread({
            val buffer = ByteArray(alignedReadBytes)
            var lastFlutterNotifyTime = 0L
            var totalCapturedSamples16k = 0L
            Log.d(TAG, "Audio capture thread started (Rate: $sampleRate, Stereo: $isStereo, RingBuf: $bufferSize, ReadChunk: $alignedReadBytes)")

            while (isCapturing) {
                val bytesRead = audioRecord?.read(buffer, 0, buffer.size) ?: -1
                if (bytesRead > 0) {
                    val rawFloat16k = processToMono16kFloat(buffer, bytesRead, sampleRate, isStereo)
                    if (rawFloat16k.isNotEmpty()) {
                        val chunkStartSample = totalCapturedSamples16k
                        totalCapturedSamples16k += rawFloat16k.size.toLong()
                        val leveledFloat = applyNoiseGatedGain(rawFloat16k)
                        // Non-blocking float enqueue directly to Sherpa-ONNX playback ASR worker with 16kHz sample offset
                        speechRecognitionHandler?.feedAudioFloatData(leveledFloat, chunkStartSample)

                        // Forward throttled 16 kHz mono PCM to Flutter for live waveform HUD (max 4 times/sec)
                        val now = System.currentTimeMillis()
                        if (now - lastFlutterNotifyTime >= 250L) {
                            lastFlutterNotifyTime = now
                            val mono16kBytes = floatToPcm16Bytes(leveledFloat)
                            mainHandler.post {
                                channel.invokeMethod("onAudioData", mono16kBytes)
                            }
                        }
                    }
                } else if (bytesRead == 0) {
                    try {
                        Thread.sleep(5)
                    } catch (_: InterruptedException) {
                        break
                    }
                } else {
                    if (isCapturing) {
                        Log.e(TAG, "AudioRecord read error: $bytesRead")
                        mainHandler.post {
                            notifyError("Audio read error: $bytesRead")
                        }
                    }
                    break
                }
            }

            Log.d(TAG, "Audio capture thread stopped")
        }, "VerbLive-AudioCapture")

        captureThread?.priority = Thread.MAX_PRIORITY
        captureThread?.start()
    }

    private fun stopCapture(result: MethodChannel.Result) {
        try {
            stopCaptureInternal()
            result.success(true)
        } catch (e: Exception) {
            result.error("STOP_FAILED", e.message, null)
        }
    }

    private fun stopCaptureInternal() {
        synchronized(captureLock) {
            if (isStoppingCapture) return
            isStoppingCapture = true
        }

        try {
            val wasActive = isCapturing || audioRecord != null || mediaProjection != null
            isCapturing = false

            val rec = audioRecord
            audioRecord = null
            try {
                rec?.stop()
            } catch (e: Exception) {
                Log.w(TAG, "Error stopping AudioRecord", e)
            }

            try {
                captureThread?.join(1200)
            } catch (_: InterruptedException) {}
            captureThread = null

            try {
                rec?.release()
            } catch (e: Exception) {
                Log.w(TAG, "Error releasing AudioRecord", e)
            }

            val proj = mediaProjection
            mediaProjection = null
            try {
                proj?.stop()
            } catch (e: Exception) {
                Log.w(TAG, "Error stopping MediaProjection", e)
            }

            resetAudioFilters()
            AudioCaptureService.stopService(activity)
            if (wasActive) {
                notifyStatus("stopped")
            }
        } finally {
            synchronized(captureLock) {
                isStoppingCapture = false
            }
        }
    }

    fun onMediaProjectionGranted(resultCode: Int, data: Intent) {
        AudioCaptureService.startService(activity, "system")

        val handled = java.util.concurrent.atomic.AtomicBoolean(false)
        val beginProjection = {
            if (handled.compareAndSet(false, true)) {
                try {
                    val projectionManager = activity.getSystemService(Context.MEDIA_PROJECTION_SERVICE)
                            as MediaProjectionManager

                    val projection = projectionManager.getMediaProjection(resultCode, data)
                        ?: throw IllegalStateException("getMediaProjection returned null")
                    mediaProjection = projection
                    projection.registerCallback(object : MediaProjection.Callback() {
                        override fun onStop() {
                            Log.d(TAG, "MediaProjection stopped by system/user")
                            stopCaptureInternal()
                        }
                    }, mainHandler)

                    val result = pendingResult
                    val mode = pendingCaptureMode
                    pendingResult = null
                    pendingCaptureMode = null

                    when (mode) {
                        "system" -> {
                            startSystemAudioCapture()
                            result?.success(true)
                        }
                        "projection" -> {
                            result?.success(true)
                        }
                        else -> {
                            result?.success(true)
                        }
                    }
                } catch (e: Exception) {
                    Log.e(TAG, "Failed to start system capture after projection grant", e)
                    try {
                        mediaProjection?.stop()
                    } catch (_: Exception) {}
                    mediaProjection = null
                    AudioCaptureService.stopService(activity)

                    val result = pendingResult
                    pendingResult = null
                    pendingCaptureMode = null
                    result?.error("CAPTURE_FAILED", e.message, null)
                }
            }
        }

        // Wait deterministically for AudioCaptureService foreground state (Android 14+ requirement),
        // with a 1200ms safety fallback trigger.
        AudioCaptureService.runWhenSystemForegroundReady {
            beginProjection()
        }
        mainHandler.postDelayed({
            beginProjection()
        }, 1200L)
    }

    fun onMediaProjectionDenied() {
        val result = pendingResult
        pendingResult = null
        pendingCaptureMode = null
        result?.error("PERMISSION_DENIED", "Media projection permission denied by user", null)
    }

    fun cleanup() {
        isCapturing = false
        AudioCaptureService.stopService(activity)
        try {
            audioRecord?.stop()
            audioRecord?.release()
        } catch (e: Exception) {
            // ignore
        }
        audioRecord = null

        try {
            mediaProjection?.stop()
        } catch (e: Exception) {
            // ignore
        }
        mediaProjection = null
    }

    private fun notifyStatus(status: String) {
        mainHandler.post {
            channel.invokeMethod("onStatusChange", status)
        }
    }

    private fun notifyError(error: String) {
        mainHandler.post {
            channel.invokeMethod("onError", error)
        }
    }
}
