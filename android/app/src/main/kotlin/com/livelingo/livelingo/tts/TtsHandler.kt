package com.livelingo.livelingo.tts

import android.app.Activity
import android.media.AudioAttributes
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.util.Log
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Locale
import java.util.UUID

/**
 * Native Android Text-to-Speech handler for spoken translated audio output.
 */
class TtsHandler(
    private val activity: Activity,
    private val channel: MethodChannel
) : MethodChannel.MethodCallHandler, TextToSpeech.OnInitListener {

    companion object {
        private const val TAG = "VerbLiveTtsHandler"
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var tts: TextToSpeech? = null
    @Volatile
    private var isInitialized = false
    @Volatile
    private var speechRate = 1.05f
    @Volatile
    private var currentLocaleTag = "en-US"

    init {
        try {
            tts = TextToSpeech(activity.applicationContext, this)
        } catch (e: Throwable) {
            Log.e(TAG, "Failed to construct Android TextToSpeech", e)
        }
    }

    override fun onInit(status: Int) {
        if (status != TextToSpeech.SUCCESS) {
            isInitialized = false
            Log.w(TAG, "TextToSpeech init failed with status=$status")
            return
        }

        isInitialized = true
        try {
            tts?.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ASSISTANCE_NAVIGATION_GUIDANCE)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build()
            )
            tts?.setSpeechRate(speechRate)
            tts?.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                override fun onStart(utteranceId: String?) {
                    notifySpeakingState(true)
                }

                override fun onDone(utteranceId: String?) {
                    notifySpeakingState(false)
                }

                @Deprecated("Deprecated in Java")
                override fun onError(utteranceId: String?) {
                    notifySpeakingState(false)
                }

                override fun onError(utteranceId: String?, errorCode: Int) {
                    notifySpeakingState(false)
                }
            })
            Log.d(TAG, "Android TextToSpeech initialized successfully")
        } catch (e: Throwable) {
            Log.w(TAG, "Error configuring TextToSpeech", e)
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "speak" -> {
                val text = call.argument<String>("text")?.trim() ?: ""
                val lang = call.argument<String>("language") ?: "en"
                val rate = (call.argument<Double>("rate") ?: speechRate.toDouble()).toFloat()
                if (text.isEmpty()) {
                    result.success(false)
                    return
                }
                result.success(speak(text, lang, rate))
            }
            "stop" -> {
                stop()
                result.success(true)
            }
            "setSpeechRate" -> {
                val rate = (call.argument<Double>("rate") ?: 1.05).toFloat().coerceIn(0.5f, 2.0f)
                speechRate = rate
                tts?.setSpeechRate(rate)
                result.success(true)
            }
            "isAvailable" -> {
                result.success(isInitialized && tts != null)
            }
            else -> result.notImplemented()
        }
    }

    private fun mapLanguageToLocale(lang: String): Locale {
        return when (lang.lowercase().split("-", "_")[0]) {
            "ta" -> Locale("ta", "IN")
            "hi" -> Locale("hi", "IN")
            "te" -> Locale("te", "IN")
            "kn" -> Locale("kn", "IN")
            "ja" -> Locale.JAPAN
            "ko" -> Locale.KOREA
            "en" -> Locale.US
            else -> Locale.forLanguageTag(lang)
        }
    }

    private fun speak(text: String, languageCode: String, rate: Float): Boolean {
        val engine = tts
        if (!isInitialized || engine == null) return false

        return try {
            val targetLocale = mapLanguageToLocale(languageCode)
            if (targetLocale.toLanguageTag() != currentLocaleTag) {
                val availability = engine.setLanguage(targetLocale)
                if (availability == TextToSpeech.LANG_MISSING_DATA ||
                    availability == TextToSpeech.LANG_NOT_SUPPORTED
                ) {
                    Log.w(TAG, "TTS voice missing for $targetLocale, falling back to default")
                } else {
                    currentLocaleTag = targetLocale.toLanguageTag()
                }
            }
            engine.setSpeechRate(rate.coerceIn(0.5f, 2.0f))

            val params = Bundle()
            val utteranceId = UUID.randomUUID().toString()
            val code = engine.speak(text, TextToSpeech.QUEUE_FLUSH, params, utteranceId)
            code == TextToSpeech.SUCCESS
        } catch (e: Throwable) {
            Log.e(TAG, "TTS speak exception", e)
            false
        }
    }

    private fun stop() {
        try {
            tts?.stop()
        } catch (_: Throwable) {}
        notifySpeakingState(false)
    }

    private fun notifySpeakingState(isSpeaking: Boolean) {
        mainHandler.post {
            try {
                channel.invokeMethod("onSpeakingStateChanged", isSpeaking)
            } catch (_: Throwable) {}
        }
    }

    fun cleanup() {
        mainHandler.removeCallbacksAndMessages(null)
        try {
            tts?.stop()
            tts?.shutdown()
        } catch (_: Throwable) {}
        tts = null
        isInitialized = false
    }
}
