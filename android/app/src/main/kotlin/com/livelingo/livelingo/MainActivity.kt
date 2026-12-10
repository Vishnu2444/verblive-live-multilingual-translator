package com.livelingo.livelingo

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.media.projection.MediaProjectionManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.annotation.NonNull
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import com.livelingo.livelingo.audio.AudioCaptureHandler
import com.livelingo.livelingo.overlay.OverlayHandler
import com.livelingo.livelingo.speech.SpeechRecognitionHandler
import com.livelingo.livelingo.tts.TtsHandler

class MainActivity : FlutterActivity() {

    companion object {
        private const val AUDIO_CHANNEL = "com.livelingo/audio_capture"
        private const val OVERLAY_CHANNEL = "com.livelingo/overlay"
        private const val SPEECH_CHANNEL = "com.livelingo/speech"
        private const val TTS_CHANNEL = "com.livelingo/tts"
        const val MEDIA_PROJECTION_REQUEST_CODE = 1001
        const val OVERLAY_PERMISSION_REQUEST_CODE = 1002
    }

    private lateinit var audioChannel: MethodChannel
    private lateinit var overlayChannel: MethodChannel
    private lateinit var speechChannel: MethodChannel
    private lateinit var ttsChannel: MethodChannel
    private lateinit var audioCaptureHandler: AudioCaptureHandler
    private lateinit var overlayHandler: OverlayHandler
    private lateinit var speechRecognitionHandler: SpeechRecognitionHandler
    private lateinit var ttsHandler: TtsHandler

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Speech recognition channel
        speechChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SPEECH_CHANNEL)
        speechRecognitionHandler = SpeechRecognitionHandler(this, speechChannel)
        speechChannel.setMethodCallHandler(speechRecognitionHandler)

        // Audio capture channel
        audioChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, AUDIO_CHANNEL)
        audioCaptureHandler = AudioCaptureHandler(this, audioChannel)
        audioCaptureHandler.setSpeechRecognitionHandler(speechRecognitionHandler)
        audioChannel.setMethodCallHandler(audioCaptureHandler)

        // Overlay channel
        overlayChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, OVERLAY_CHANNEL)
        overlayHandler = OverlayHandler(this, overlayChannel)
        overlayChannel.setMethodCallHandler(overlayHandler)

        // Text-to-Speech channel
        ttsChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, TTS_CHANNEL)
        ttsHandler = TtsHandler(this, ttsChannel)
        ttsChannel.setMethodCallHandler(ttsHandler)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        when (requestCode) {
            MEDIA_PROJECTION_REQUEST_CODE -> {
                if (resultCode == Activity.RESULT_OK && data != null) {
                    audioCaptureHandler.onMediaProjectionGranted(resultCode, data)
                } else {
                    audioCaptureHandler.onMediaProjectionDenied()
                }
            }
            OVERLAY_PERMISSION_REQUEST_CODE -> {
                val granted = Settings.canDrawOverlays(this)
                overlayHandler.onOverlayPermissionResult(granted)
            }
        }
    }

    override fun onResume() {
        super.onResume()
        if (::overlayHandler.isInitialized) {
            overlayHandler.checkAndResolvePendingPermission()
        }
    }

    override fun onDestroy() {
        speechRecognitionHandler.cleanup()
        audioCaptureHandler.cleanup()
        overlayHandler.cleanup()
        ttsHandler.cleanup()
        super.onDestroy()
    }
}
