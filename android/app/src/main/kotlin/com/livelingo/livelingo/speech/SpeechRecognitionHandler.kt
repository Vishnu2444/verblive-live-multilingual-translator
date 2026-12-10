package com.livelingo.livelingo.speech

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.util.Log
import com.k2fsa.sherpa.onnx.FeatureConfig
import com.k2fsa.sherpa.onnx.OfflineDolphinModelConfig
import com.k2fsa.sherpa.onnx.OfflineModelConfig
import com.k2fsa.sherpa.onnx.OfflineMoonshineModelConfig
import com.k2fsa.sherpa.onnx.OfflineNemoEncDecCtcModelConfig
import com.k2fsa.sherpa.onnx.OfflineOmnilingualAsrCtcModelConfig
import com.k2fsa.sherpa.onnx.OfflineRecognizer
import com.k2fsa.sherpa.onnx.OfflineRecognizerConfig
import com.k2fsa.sherpa.onnx.OfflineSenseVoiceModelConfig
import com.k2fsa.sherpa.onnx.OfflineSpeechDenoiser
import com.k2fsa.sherpa.onnx.OfflineSpeechDenoiserConfig
import com.k2fsa.sherpa.onnx.OfflineSpeechDenoiserGtcrnModelConfig
import com.k2fsa.sherpa.onnx.OfflineSpeechDenoiserModelConfig
import com.k2fsa.sherpa.onnx.OfflineTransducerModelConfig
import com.k2fsa.sherpa.onnx.OfflineWhisperModelConfig
import com.k2fsa.sherpa.onnx.SileroVadModelConfig
import com.k2fsa.sherpa.onnx.SpokenLanguageIdentification
import com.k2fsa.sherpa.onnx.SpokenLanguageIdentificationConfig
import com.k2fsa.sherpa.onnx.SpokenLanguageIdentificationWhisperConfig
import com.k2fsa.sherpa.onnx.Vad
import com.k2fsa.sherpa.onnx.VadModelConfig
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.apache.commons.compress.archivers.tar.TarArchiveInputStream
import org.apache.commons.compress.compressors.bzip2.BZip2CompressorInputStream
import java.io.BufferedInputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.Locale
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import kotlin.math.sqrt

/**
 * Universal Dual-Engine Speech Recognition Handler for VerbLive.
 *
 * Engine 1: Android native SpeechRecognizer for Microphone mode (untouched).
 * Engine 2: Sherpa-ONNX (GTCRN Speech Denoiser + Silero Neural VAD + Parakeet TDT-CTC 110M /
 *           Moonshine v2 / Dolphin / Omnilingual) running asynchronously on AudioPlaybackCapture PCM.
 */
class SpeechRecognitionHandler(
    private val activity: Activity,
    private val channel: MethodChannel
) : MethodChannel.MethodCallHandler, RecognitionListener {

    companion object {
        private const val TAG = "SpeechRecognitionHandler"
        private const val SAMPLE_RATE = 16000
        private const val VAD_WINDOW_SIZE = 512 // 32ms @ 16kHz
        private const val VAD_PRE_ROLL_SAMPLES = 4800 // 300ms pre-roll preserves soft initial consonants
        private const val TARGET_OVERLAP_SEGMENT_SAMPLES = 48000 // 3.0s small Whisper/ASR segments
        private const val SEGMENT_OVERLAP_SAMPLES = 8000 // 0.5s overlap between adjacent speech windows
        private const val MIN_PARTIAL_SAMPLES = 16000 // 1.0s before first partial preview
        private const val MIN_FINAL_SAMPLES = 4800 // 300ms minimum real speech segment
        private const val MIN_SLI_SAMPLES = 19200 // 1.2s minimum audio for acoustic language ID
        private const val PARTIAL_DECODE_INTERVAL_MS = 700L

        private const val SILERO_VAD_ASSET = "sherpa-onnx/silero_vad.onnx"
        private const val GTCRN_DENOISER_ASSET = "sherpa-onnx/gtcrn_simple.onnx"
        private const val BUNDLED_MOONSHINE_EN_ASSET = "sherpa-onnx/moonshine-tiny-en"

        const val MODEL_PARAKEET_110M_EN = "parakeet_110m_en"
        const val MODEL_PARAKEET_06B_EN = "parakeet_06b_en"
        const val MODEL_PARAKEET_06B_V3 = "parakeet_06b_v3"
        const val MODEL_SENSE_VOICE_MULTI = "sense_voice_multi"
        const val MODEL_MOONSHINE_TINY_EN = "moonshine_tiny_en"
        const val MODEL_MOONSHINE_BASE_EN = "moonshine_base_en"
        const val MODEL_MOONSHINE_TINY_JA = "moonshine_tiny_ja"
        const val MODEL_MOONSHINE_BASE_JA = "moonshine_base_ja"
        const val MODEL_MOONSHINE_TINY_KO = "moonshine_tiny_ko"
        const val MODEL_DOLPHIN_MULTI = "dolphin_multi_indic"
        const val MODEL_OMNILINGUAL_300M = "omnilingual_300m"
        const val MODEL_WHISPER_TINY_MULTI = "whisper_tiny_multi"
        const val MODEL_WHISPER_BASE_MULTI = "whisper_base_multi"
        const val MODEL_WHISPER_SMALL_MULTI = "whisper_small_multi"

        private data class ModelFileSpec(
            val fileName: String,
            val url: String,
            val expectedBytes: Long
        )

        private val MODEL_HF_FILE_SPECS = mapOf(
            MODEL_MOONSHINE_TINY_EN to listOf(
                ModelFileSpec(
                    "encoder_model.ort",
                    "https://huggingface.co/csukuangfj2/sherpa-onnx-moonshine-tiny-en-quantized-2026-02-27/resolve/main/encoder_model.ort",
                    13281600L
                ),
                ModelFileSpec(
                    "decoder_model_merged.ort",
                    "https://huggingface.co/csukuangfj2/sherpa-onnx-moonshine-tiny-en-quantized-2026-02-27/resolve/main/decoder_model_merged.ort",
                    30412256L
                ),
                ModelFileSpec(
                    "tokens.txt",
                    "https://huggingface.co/csukuangfj2/sherpa-onnx-moonshine-tiny-en-quantized-2026-02-27/resolve/main/tokens.txt",
                    549350L
                )
            ),
            MODEL_MOONSHINE_BASE_EN to listOf(
                ModelFileSpec(
                    "encoder_model.ort",
                    "https://huggingface.co/csukuangfj2/sherpa-onnx-moonshine-base-en-quantized-2026-02-27/resolve/main/encoder_model.ort",
                    31326816L
                ),
                ModelFileSpec(
                    "decoder_model_merged.ort",
                    "https://huggingface.co/csukuangfj2/sherpa-onnx-moonshine-base-en-quantized-2026-02-27/resolve/main/decoder_model_merged.ort",
                    109424400L
                ),
                ModelFileSpec(
                    "tokens.txt",
                    "https://huggingface.co/csukuangfj2/sherpa-onnx-moonshine-base-en-quantized-2026-02-27/resolve/main/tokens.txt",
                    549350L
                )
            ),
            MODEL_MOONSHINE_TINY_JA to listOf(
                ModelFileSpec(
                    "encoder_model.ort",
                    "https://huggingface.co/csukuangfj2/sherpa-onnx-moonshine-tiny-ja-quantized-2026-02-27/resolve/main/encoder_model.ort",
                    13238184L
                ),
                ModelFileSpec(
                    "decoder_model_merged.ort",
                    "https://huggingface.co/csukuangfj2/sherpa-onnx-moonshine-tiny-ja-quantized-2026-02-27/resolve/main/decoder_model_merged.ort",
                    58327272L
                ),
                ModelFileSpec(
                    "tokens.txt",
                    "https://huggingface.co/csukuangfj2/sherpa-onnx-moonshine-tiny-ja-quantized-2026-02-27/resolve/main/tokens.txt",
                    549350L
                )
            ),
            MODEL_MOONSHINE_TINY_KO to listOf(
                ModelFileSpec(
                    "encoder_model.ort",
                    "https://huggingface.co/csukuangfj2/sherpa-onnx-moonshine-tiny-ko-quantized-2026-02-27/resolve/main/encoder_model.ort",
                    13238176L
                ),
                ModelFileSpec(
                    "decoder_model_merged.ort",
                    "https://huggingface.co/csukuangfj2/sherpa-onnx-moonshine-tiny-ko-quantized-2026-02-27/resolve/main/decoder_model_merged.ort",
                    58327336L
                ),
                ModelFileSpec(
                    "tokens.txt",
                    "https://huggingface.co/csukuangfj2/sherpa-onnx-moonshine-tiny-ko-quantized-2026-02-27/resolve/main/tokens.txt",
                    549350L
                )
            ),
            MODEL_DOLPHIN_MULTI to listOf(
                ModelFileSpec(
                    "model.int8.onnx",
                    "https://huggingface.co/csukuangfj/sherpa-onnx-dolphin-base-ctc-multi-lang-int8-2025-04-02/resolve/main/model.int8.onnx",
                    103729802L
                ),
                ModelFileSpec(
                    "tokens.txt",
                    "https://huggingface.co/csukuangfj/sherpa-onnx-dolphin-base-ctc-multi-lang-int8-2025-04-02/resolve/main/tokens.txt",
                    504662L
                )
            ),
            MODEL_OMNILINGUAL_300M to listOf(
                ModelFileSpec(
                    "model.int8.onnx",
                    "https://huggingface.co/csukuangfj2/sherpa-onnx-omnilingual-asr-1600-languages-300M-ctc-int8-2025-11-12/resolve/main/model.int8.onnx",
                    365352120L
                ),
                ModelFileSpec(
                    "tokens.txt",
                    "https://huggingface.co/csukuangfj2/sherpa-onnx-omnilingual-asr-1600-languages-300M-ctc-int8-2025-11-12/resolve/main/tokens.txt",
                    86423L
                )
            ),
            MODEL_WHISPER_TINY_MULTI to listOf(
                ModelFileSpec(
                    "tiny-encoder.int8.onnx",
                    "https://huggingface.co/csukuangfj/sherpa-onnx-whisper-tiny/resolve/main/tiny-encoder.int8.onnx",
                    12937772L
                ),
                ModelFileSpec(
                    "tiny-decoder.int8.onnx",
                    "https://huggingface.co/csukuangfj/sherpa-onnx-whisper-tiny/resolve/main/tiny-decoder.int8.onnx",
                    89855401L
                ),
                ModelFileSpec(
                    "tiny-tokens.txt",
                    "https://huggingface.co/csukuangfj/sherpa-onnx-whisper-tiny/resolve/main/tiny-tokens.txt",
                    816730L
                )
            ),
            MODEL_WHISPER_BASE_MULTI to listOf(
                ModelFileSpec(
                    "base-encoder.int8.onnx",
                    "https://huggingface.co/csukuangfj/sherpa-onnx-whisper-base/resolve/main/base-encoder.int8.onnx",
                    29120534L
                ),
                ModelFileSpec(
                    "base-decoder.int8.onnx",
                    "https://huggingface.co/csukuangfj/sherpa-onnx-whisper-base/resolve/main/base-decoder.int8.onnx",
                    130672026L
                ),
                ModelFileSpec(
                    "base-tokens.txt",
                    "https://huggingface.co/csukuangfj/sherpa-onnx-whisper-base/resolve/main/base-tokens.txt",
                    816730L
                )
            ),
            MODEL_WHISPER_SMALL_MULTI to listOf(
                ModelFileSpec(
                    "small-encoder.int8.onnx",
                    "https://huggingface.co/csukuangfj/sherpa-onnx-whisper-small/resolve/main/small-encoder.int8.onnx",
                    112442483L
                ),
                ModelFileSpec(
                    "small-decoder.int8.onnx",
                    "https://huggingface.co/csukuangfj/sherpa-onnx-whisper-small/resolve/main/small-decoder.int8.onnx",
                    262226114L
                ),
                ModelFileSpec(
                    "small-tokens.txt",
                    "https://huggingface.co/csukuangfj/sherpa-onnx-whisper-small/resolve/main/small-tokens.txt",
                    816730L
                )
            ),
            MODEL_SENSE_VOICE_MULTI to listOf(
                ModelFileSpec(
                    "model.int8.onnx",
                    "https://huggingface.co/csukuangfj/sherpa-onnx-sense-voice-zh-en-ja-ko-yue-int8-2025-09-09/resolve/main/model.int8.onnx",
                    237115547L
                ),
                ModelFileSpec(
                    "tokens.txt",
                    "https://huggingface.co/csukuangfj/sherpa-onnx-sense-voice-zh-en-ja-ko-yue-int8-2025-09-09/resolve/main/tokens.txt",
                    315894L
                )
            ),
            MODEL_MOONSHINE_BASE_JA to listOf(
                ModelFileSpec(
                    "encoder_model.ort",
                    "https://huggingface.co/csukuangfj2/sherpa-onnx-moonshine-base-ja-quantized-2026-02-27/resolve/main/encoder_model.ort",
                    31326816L
                ),
                ModelFileSpec(
                    "decoder_model_merged.ort",
                    "https://huggingface.co/csukuangfj2/sherpa-onnx-moonshine-base-ja-quantized-2026-02-27/resolve/main/decoder_model_merged.ort",
                    109424424L
                ),
                ModelFileSpec(
                    "tokens.txt",
                    "https://huggingface.co/csukuangfj2/sherpa-onnx-moonshine-base-ja-quantized-2026-02-27/resolve/main/tokens.txt",
                    549350L
                )
            ),
            MODEL_PARAKEET_06B_EN to listOf(
                ModelFileSpec(
                    "encoder.int8.onnx",
                    "https://huggingface.co/csukuangfj/sherpa-onnx-nemo-parakeet-tdt-0.6b-v2-int8/resolve/main/encoder.int8.onnx",
                    652282309L
                ),
                ModelFileSpec(
                    "decoder.int8.onnx",
                    "https://huggingface.co/csukuangfj/sherpa-onnx-nemo-parakeet-tdt-0.6b-v2-int8/resolve/main/decoder.int8.onnx",
                    7257753L
                ),
                ModelFileSpec(
                    "joiner.int8.onnx",
                    "https://huggingface.co/csukuangfj/sherpa-onnx-nemo-parakeet-tdt-0.6b-v2-int8/resolve/main/joiner.int8.onnx",
                    1739080L
                ),
                ModelFileSpec(
                    "tokens.txt",
                    "https://huggingface.co/csukuangfj/sherpa-onnx-nemo-parakeet-tdt-0.6b-v2-int8/resolve/main/tokens.txt",
                    9384L
                )
            ),
            MODEL_PARAKEET_06B_V3 to listOf(
                ModelFileSpec(
                    "encoder.int8.onnx",
                    "https://huggingface.co/csukuangfj/sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8/resolve/main/encoder.int8.onnx",
                    652282294L
                ),
                ModelFileSpec(
                    "decoder.int8.onnx",
                    "https://huggingface.co/csukuangfj/sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8/resolve/main/decoder.int8.onnx",
                    11845274L
                ),
                ModelFileSpec(
                    "joiner.int8.onnx",
                    "https://huggingface.co/csukuangfj/sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8/resolve/main/joiner.int8.onnx",
                    6355277L
                ),
                ModelFileSpec(
                    "tokens.txt",
                    "https://huggingface.co/csukuangfj/sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8/resolve/main/tokens.txt",
                    93939L
                )
            )
        )

        private val MODEL_DOWNLOAD_URLS = mapOf(
            MODEL_PARAKEET_110M_EN to "https://github.com/k2fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-nemo-parakeet_tdt_ctc_110m-en-36000-int8.tar.bz2",
            MODEL_PARAKEET_06B_EN to "https://github.com/k2fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-nemo-parakeet-tdt-0.6b-v2-int8.tar.bz2",
            MODEL_PARAKEET_06B_V3 to "https://github.com/k2fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8.tar.bz2",
            MODEL_SENSE_VOICE_MULTI to "https://github.com/k2fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-sense-voice-zh-en-ja-ko-yue-int8-2025-09-09.tar.bz2",
            MODEL_MOONSHINE_TINY_EN to "https://github.com/k2fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-moonshine-tiny-en-quantized-2026-02-27.tar.bz2",
            MODEL_MOONSHINE_BASE_EN to "https://github.com/k2fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-moonshine-base-en-quantized-2026-02-27.tar.bz2",
            MODEL_MOONSHINE_TINY_JA to "https://github.com/k2fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-moonshine-tiny-ja-quantized-2026-02-27.tar.bz2",
            MODEL_MOONSHINE_BASE_JA to "https://github.com/k2fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-moonshine-base-ja-quantized-2026-02-27.tar.bz2",
            MODEL_MOONSHINE_TINY_KO to "https://github.com/k2fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-moonshine-tiny-ko-quantized-2026-02-27.tar.bz2",
            MODEL_DOLPHIN_MULTI to "https://github.com/k2fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-dolphin-base-ctc-multi-lang-int8-2025-04-02.tar.bz2",
            MODEL_OMNILINGUAL_300M to "https://github.com/k2fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-omnilingual-asr-1600-languages-300M-ctc-v2-int8-2026-02-05.tar.bz2",
            MODEL_WHISPER_TINY_MULTI to "https://github.com/k2fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-whisper-tiny.tar.bz2",
            MODEL_WHISPER_BASE_MULTI to "https://github.com/k2fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-whisper-base.tar.bz2",
            MODEL_WHISPER_SMALL_MULTI to "https://github.com/k2fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-whisper-small.tar.bz2"
        )

        private val ENGLISH_HESITATION_ONLY = setOf(
            "uh", "um", "ah", "eh", "oh", "hm", "hmm", "hmmm", "mm", "mmm", "mhm",
            "uhh", "umm", "ahh", "ohh", "erm", "huh", "shh", "la", "na", "da", "ha"
        )

        private val ENGLISH_STOP_SOUP = setOf(
            "a", "an", "the", "of", "in", "on", "at", "to", "for", "by", "as", "or",
            "uh", "um", "ah", "eh", "oh", "hm", "hmm", "mm", "mmm", "mhm",
            "la", "na", "da", "ka", "ta", "pa", "ba", "ma", "ya", "wa", "ra", "sa", "ha", "ga", "ja"
        )

        private val ENGLISH_CORE_WORDS = setOf(
            // Pronouns & determiners & basic verbs
            "i", "me", "my", "mine", "myself", "you", "your", "yours", "yourself",
            "he", "him", "his", "she", "her", "hers", "it", "its", "itself",
            "we", "us", "our", "ours", "they", "them", "their", "theirs",
            "this", "that", "these", "those", "here", "there", "where", "when", "why", "how",
            "who", "whom", "whose", "which", "what", "whatever", "whoever", "whichever",
            "all", "both", "each", "every", "any", "some", "many", "much", "more", "most",
            "few", "less", "least", "other", "another", "such", "own", "same", "only",
            "am", "is", "are", "was", "were", "be", "been", "being",
            "have", "has", "had", "having", "do", "does", "did", "done", "doing",
            "will", "would", "shall", "should", "can", "could", "may", "might", "must",
            // Prepositions & conjunctions & adverbs
            "and", "but", "or", "nor", "for", "yet", "so", "if", "else", "then", "than",
            "because", "while", "although", "though", "unless", "until", "since", "before", "after",
            "during", "through", "across", "around", "about", "above", "below", "under", "over",
            "between", "among", "against", "within", "without", "into", "onto", "from", "with",
            "yes", "no", "not", "never", "always", "often", "sometimes", "usually", "already",
            "still", "just", "now", "today", "tomorrow", "yesterday", "tonight", "soon", "later",
            "early", "late", "again", "once", "twice", "very", "too", "also", "even", "really",
            "actually", "basically", "literally", "probably", "maybe", "perhaps", "definitely",
            "certainly", "clearly", "simply", "quickly", "slowly", "easily", "well", "better", "best",
            "bad", "worse", "worst", "good", "great", "nice", "fine", "cool", "okay", "ok", "sure",
            "right", "wrong", "true", "false", "real", "fake", "new", "old", "young", "big", "small",
            "large", "little", "long", "short", "high", "low", "fast", "slow", "hard", "easy",
            "hot", "cold", "warm", "dark", "light", "bright", "clean", "clear", "full", "empty",
            "open", "close", "closed", "free", "ready", "busy", "happy", "sad", "angry", "sorry",
            "please", "thank", "thanks", "welcome", "hello", "hi", "hey", "bye", "goodbye", "yeah", "yep", "nope",
            // Common verbs
            "say", "says", "said", "tell", "told", "speak", "spoke", "talk", "talked", "ask", "asked",
            "answer", "mean", "meant", "know", "knew", "known", "think", "thought", "believe",
            "feel", "felt", "see", "saw", "seen", "look", "looked", "watch", "watched", "hear", "heard",
            "listen", "listened", "want", "wanted", "need", "needed", "like", "liked", "love", "loved",
            "hate", "use", "used", "using", "make", "made", "making", "get", "got", "gotten", "getting",
            "give", "gave", "given", "take", "took", "taken", "taking", "go", "goes", "went", "gone", "going",
            "come", "came", "coming", "leave", "left", "stay", "stayed", "keep", "kept", "hold", "held",
            "bring", "brought", "put", "set", "run", "ran", "walk", "walked", "move", "moved",
            "turn", "turned", "start", "started", "begin", "began", "stop", "stopped", "end", "ended",
            "try", "tried", "help", "helped", "work", "worked", "play", "played", "live", "lived",
            "show", "showed", "shown", "find", "found", "lose", "lost", "win", "won", "buy", "bought",
            "pay", "paid", "sell", "sold", "read", "write", "wrote", "written", "learn", "learned",
            "teach", "taught", "build", "built", "create", "created", "change", "changed", "add", "added",
            "remove", "check", "checked", "test", "tested", "fix", "fixed", "save", "saved", "load", "loaded",
            "send", "sent", "call", "called", "wait", "waited", "meet", "met", "let", "allow", "allowed",
            "seem", "seemed", "become", "became", "remain", "happen", "happened", "remember", "forget", "forgot",
            "understand", "understood", "agree", "agreed", "hope", "hoped", "wish", "expect", "wonder",
            "sleep", "eat", "ate", "drink", "drank", "drive", "drove", "fly", "flew", "sit", "sat", "stand", "stood",
            "break", "broke", "cut", "fall", "fell", "grow", "grew", "kill", "die", "died", "born",
            "open", "opened", "pull", "push", "pick", "drop", "wear", "wore", "carry", "pass", "passed",
            // Common nouns & numbers
            "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
            "hundred", "thousand", "million", "billion", "first", "second", "third", "next", "last",
            "time", "year", "years", "month", "months", "week", "weeks", "day", "days", "hour", "hours",
            "minute", "minutes", "moment", "morning", "afternoon", "evening", "night",
            "man", "men", "woman", "women", "person", "people", "child", "children", "kid", "kids",
            "boy", "girl", "guy", "guys", "friend", "friends", "family", "mother", "mom", "father", "dad",
            "brother", "sister", "son", "daughter", "husband", "wife", "name", "life", "world", "country",
            "city", "state", "place", "home", "house", "room", "door", "window", "car", "road", "street",
            "way", "thing", "things", "stuff", "part", "side", "point", "case", "fact", "idea", "reason",
            "problem", "issue", "question", "story", "news", "word", "words", "language", "english",
            "book", "page", "line", "text", "message", "email", "letter", "number", "data", "code", "file",
            "app", "apps", "phone", "screen", "device", "computer", "laptop", "system", "network", "internet",
            "video", "videos", "audio", "sound", "voice", "music", "song", "movie", "show", "channel",
            "game", "games", "player", "stream", "live", "caption", "captions", "subtitle", "subtitles",
            "user", "users", "account", "team", "group", "company", "business", "market", "money", "price",
            "cost", "value", "job", "work", "school", "class", "student", "teacher", "power", "energy",
            "water", "food", "air", "fire", "earth", "sun", "moon", "hand", "hands", "head", "eye", "eyes",
            "face", "mind", "heart", "body", "level", "step", "steps", "type", "kind", "sort", "form",
            "order", "result", "results", "effect", "change", "plan", "process", "project", "service",
            "feature", "option", "mode", "setting", "settings", "model", "models", "version", "update",
            "error", "bug", "click", "tap", "button", "link", "site", "website", "server", "cloud",
            "please", "really", "everything", "something", "nothing", "anything", "everyone", "someone",
            "anyone", "nobody", "everybody", "somewhere", "anywhere", "everywhere", "together", "alone",
            "different", "important", "possible", "available", "special", "public", "private", "local",
            "real", "exact", "single", "double", "main", "major", "common", "similar", "simple", "direct",
            "human", "social", "national", "global", "general", "natural", "personal", "original", "final"
        )
    }

    private class PcmChunk(
        val samples: FloatArray,
        val startSample: Long,
        val isStopPill: Boolean = false
    )

    private class DecodeTask(
        val samples: FloatArray,
        val epoch: Int,
        val sessionId: Int,
        val isFinal: Boolean,
        val startMs: Long = 0L,
        val endMs: Long = 0L,
        val overlapMs: Int = 0,
        val preRollMs: Int = 0,
        val stopPill: Boolean = false
    )

    private data class DecodedSpeechResult(
        val text: String,
        val detectedLang: String,
        val startMs: Long,
        val endMs: Long,
        val segments: List<Map<String, Any>>
    )

    /** Primitive Float32 accumulator/ring to eliminate boxing GC churn on real-time audio. */
    private class FloatAccumulator(initialCapacity: Int) {
        private var buf = FloatArray(initialCapacity.coerceAtLeast(1024))
        var size: Int = 0
            private set

        fun append(src: FloatArray) {
            if (src.isEmpty()) return
            val needed = size + src.size
            if (needed > buf.size) {
                var newCap = buf.size * 2
                while (newCap < needed) newCap *= 2
                buf = buf.copyOf(newCap)
            }
            System.arraycopy(src, 0, buf, size, src.size)
            size += src.size
        }

        fun appendCapped(src: FloatArray, maxSize: Int) {
            append(src)
            if (size > maxSize) {
                consumePrefix(size - maxSize)
            }
        }

        fun consumePrefix(count: Int) {
            if (count <= 0) return
            if (count >= size) {
                size = 0
                return
            }
            val rem = size - count
            System.arraycopy(buf, count, buf, 0, rem)
            size = rem
        }

        fun slice(offset: Int, length: Int): FloatArray {
            val copy = FloatArray(length)
            System.arraycopy(buf, offset, copy, 0, length)
            return copy
        }

        fun toFloatArray(): FloatArray {
            return if (size == 0) FloatArray(0) else buf.copyOf(size)
        }

        fun clear() {
            size = 0
        }
    }

    // Engine 1: Android native SpeechRecognizer (for Microphone mode)
    private var speechRecognizer: SpeechRecognizer? = null
    private var recognitionIntent: Intent? = null
    @Volatile
    private var isListeningSessionRequested = false
    private var isRecognizing = false
    @Volatile
    private var activeMode = "mic" // "mic" or "playback"
    private var errorCount = 0

    // Engine 2: Sherpa-ONNX (GTCRN Neural Denoiser + Silero Neural VAD + Decoupled OfflineRecognizer + Spoken Language ID)
    private val modelInitLock = Any()
    private val vadLock = Any()
    private val denoiserLock = Any()
    private val recLock = Any()
    private val sliLock = Any()
    private var vad: Vad? = null
    private var offlineDenoiser: OfflineSpeechDenoiser? = null
    private var offlineRecognizer: OfflineRecognizer? = null
    private var spokenLanguageId: SpokenLanguageIdentification? = null
    private var loadedModelId: String = ""
    private var loadedRecognizerLanguage: String = ""
    @Volatile
    private var isAsrInitializing = false

    // Decoupled async queues so AudioRecord & VAD never stall during ASR decode
    private val pcmQueue = LinkedBlockingQueue<PcmChunk>(400)
    private val decodeQueue = LinkedBlockingQueue<DecodeTask>(24)
    private val utteranceEpoch = AtomicInteger(0)
    private val sessionEpoch = AtomicInteger(0)
    private val captionSequence = AtomicInteger(0)
    @Volatile
    private var fallbackSampleCursor16k = 0L
    @Volatile
    private var isDecodingNow = false
    @Volatile
    private var lastDecodeDurationMs = 0L
    private var vadWorkerThread: Thread? = null
    private var decodeWorkerThread: Thread? = null
    @Volatile
    private var isWorkerRunning = false
    @Volatile
    private var flushRequested = false
    @Volatile
    private var resetPipelineRequested = false
    private val activeDownloadIds = java.util.Collections.synchronizedSet(mutableSetOf<String>())

    @Volatile
    private var activeLanguage = "auto"
    @Volatile
    private var activeProcessingMode = "hybrid" // "local", "hybrid", or "cloud"
    private var activeLocaleTag = "en-US"
    private val mainHandler = Handler(Looper.getMainLooper())
    private var lastPartialText = ""
    private var lastFinalText = ""
    private var lastRmsNotifyTime = 0L

    init {
        initDefaultSherpaInBackground()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "startListening" -> {
                val lang = call.argument<String>("language") ?: "auto"
                val mode = call.argument<String>("mode") ?: "mic"
                val procMode = call.argument<String>("processingMode")
                if (!procMode.isNullOrBlank()) {
                    activeProcessingMode = procMode
                }
                startListening(lang, mode, result)
            }
            "setProcessingMode" -> {
                val procMode = call.argument<String>("processingMode") ?: "hybrid"
                val changed = procMode != activeProcessingMode
                activeProcessingMode = procMode
                Log.d(TAG, "Processing mode set to $procMode (changed=$changed)")
                if (changed && isListeningSessionRequested && activeMode != "playback") {
                    mainHandler.post {
                        try {
                            speechRecognizer?.stopListening()
                            speechRecognizer?.cancel()
                        } catch (_: Exception) {}
                        buildRecognitionIntent()
                        startListeningInternal()
                    }
                }
                result.success(true)
            }
            "setSourceLanguage" -> {
                val lang = call.argument<String>("language") ?: "auto"
                val changed = lang != activeLanguage
                activeLanguage = lang
                activeLocaleTag = mapLanguageToLocaleTag(lang)
                if (changed && isListeningSessionRequested) {
                    sessionEpoch.incrementAndGet()
                    lastPartialText = ""
                    lastFinalText = ""
                    if (activeMode == "playback") {
                        pcmQueue.clear()
                        decodeQueue.clear()
                        resetPipelineRequested = true
                        utteranceEpoch.incrementAndGet()
                        captionSequence.set(0)
                        fallbackSampleCursor16k = 0L
                        Thread({
                            ensureModelForLanguage(lang, autoDownloadIfMissing = true)
                        }, "VerbLive-SwitchModel").start()
                    } else {
                        mainHandler.post {
                            try {
                                speechRecognizer?.stopListening()
                                speechRecognizer?.cancel()
                            } catch (_: Exception) {}
                            buildRecognitionIntent()
                            startListeningInternal()
                        }
                    }
                }
                result.success(true)
            }
            "stopListening" -> {
                stopListening(result)
            }
            "loadModel" -> {
                val modelPath = call.argument<String>("modelPath")
                if (modelPath != null) {
                    Thread({
                        val success = loadCustomModelDirectory(File(modelPath), MODEL_PARAKEET_110M_EN)
                        mainHandler.post { result.success(success) }
                    }, "VerbLive-LoadModel").start()
                } else {
                    result.error("INVALID_ARGS", "modelPath cannot be null", null)
                }
            }
            "installSherpaModel" -> {
                val modelId = call.argument<String>("modelId")
                val customUrl = call.argument<String>("url")
                if (modelId != null) {
                    Thread({
                        val success = downloadAndInstallModel(modelId, customUrl)
                        if (success && activeMode == "playback") {
                            ensureModelForLanguage(activeLanguage, autoDownloadIfMissing = false)
                        }
                        mainHandler.post { result.success(success) }
                    }, "VerbLive-ModelInstaller").start()
                } else {
                    result.error("INVALID_ARGS", "modelId cannot be null", null)
                }
            }
            "deleteSherpaModel" -> {
                val modelId = call.argument<String>("modelId")
                if (modelId != null && modelId != MODEL_MOONSHINE_TINY_EN) {
                    Thread({
                        val deleted = deleteModelFromDisk(modelId)
                        mainHandler.post { result.success(deleted) }
                    }, "VerbLive-ModelDelete").start()
                } else {
                    result.success(false)
                }
            }
            "getDownloadedModels" -> {
                result.success(getInstalledModelIds())
            }
            "installModelFromZip" -> {
                // Backward compatibility method name -> routes to Sherpa model installer if passed a known id or zip
                val pathOrId = call.argument<String>("zipPath")
                if (pathOrId != null && MODEL_DOWNLOAD_URLS.containsKey(pathOrId)) {
                    Thread({
                        val success = downloadAndInstallModel(pathOrId, null)
                        mainHandler.post { result.success(success) }
                    }, "VerbLive-ModelInstaller").start()
                } else {
                    result.success(false)
                }
            }
            "isModelLoaded" -> {
                synchronized(recLock) {
                    val hasVad = synchronized(vadLock) { vad != null }
                    result.success(hasVad && offlineRecognizer != null)
                }
            }
            "isAvailable" -> {
                val available = SpeechRecognizer.isRecognitionAvailable(activity.applicationContext)
                synchronized(recLock) {
                    result.success(available || offlineRecognizer != null)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun mapLanguageToLocaleTag(lang: String): String {
        return when (lang.lowercase()) {
            "ja" -> "ja-JP"
            "ta" -> "ta-IN"
            "hi" -> "hi-IN"
            "te" -> "te-IN"
            "kn" -> "kn-IN"
            "ko" -> "ko-KR"
            "en" -> "en-IN"
            "auto" -> {
                val def = Locale.getDefault().toLanguageTag()
                if (def.isNotEmpty()) def else "en-IN"
            }
            else -> {
                if (lang.contains("-")) lang else "${lang}-IN"
            }
        }
    }

    private fun startListening(languageCode: String, mode: String, result: MethodChannel.Result? = null) {
        activeLanguage = languageCode
        activeMode = mode
        activeLocaleTag = mapLanguageToLocaleTag(languageCode)
        val currentSession = sessionEpoch.incrementAndGet()
        isListeningSessionRequested = true
        isRecognizing = false
        errorCount = 0
        lastPartialText = ""
        lastFinalText = ""

        Log.d(TAG, "Starting speech recognition: lang=$languageCode ($activeLocaleTag), mode=$mode, session=$currentSession")

        if (mode == "playback") {
            // CRITICAL: Stop and cancel the microphone SpeechRecognizer immediately!
            mainHandler.removeCallbacks(restartRunnable)
            mainHandler.post {
                try {
                    speechRecognizer?.stopListening()
                    speechRecognizer?.cancel()
                } catch (e: Exception) {
                    // ignore
                }
                isRecognizing = true
                pcmQueue.clear()
                decodeQueue.clear()
                flushRequested = false
                resetPipelineRequested = true
                utteranceEpoch.incrementAndGet()
                captionSequence.set(0)
                fallbackSampleCursor16k = 0L
                pcmQueue.offer(PcmChunk(FloatArray(0), 0L))
                startAsrWorkerIfNeeded()

                Thread({
                    ensureModelForLanguage(languageCode, autoDownloadIfMissing = true)
                }, "VerbLive-EnsureModel").start()

                Log.d(TAG, "Playback mode active: Microphone SpeechRecognizer disabled. Sherpa-ONNX streaming active.")
                result?.success(true)
            }
            return
        }

        // Microphone mode (Engine 1)
        stopAsrWorker()
        mainHandler.post {
            try {
                if (speechRecognizer == null) {
                    initSpeechRecognizer()
                }
                buildRecognitionIntent()
                startListeningInternal()
                result?.success(true)
            } catch (e: Exception) {
                Log.e(TAG, "Failed in startListening for mode=$mode", e)
                result?.success(true)
            }
        }
    }

    private fun initSpeechRecognizer() {
        try {
            speechRecognizer?.destroy()
        } catch (e: Exception) {
            // ignore
        }
        speechRecognizer = null

        try {
            speechRecognizer = SpeechRecognizer.createSpeechRecognizer(activity.applicationContext).apply {
                setRecognitionListener(this@SpeechRecognitionHandler)
            }
            Log.d(TAG, "SpeechRecognizer created successfully")
        } catch (e: Exception) {
            Log.e(TAG, "Failed to create SpeechRecognizer", e)
        }
    }

    private fun buildRecognitionIntent() {
        recognitionIntent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, activeLocaleTag)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_PREFERENCE, activeLocaleTag)
            if (activeLanguage == "auto") {
                putExtra(
                    "android.speech.extra.EXTRA_ADDITIONAL_LANGUAGES",
                    arrayOf("en-IN", "ta-IN", "hi-IN", "te-IN", "kn-IN", "ja-JP", "ko-KR")
                )
            }
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
            putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, activity.packageName)
            putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, activeProcessingMode == "local")
            putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, 1200L)
            putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_POSSIBLY_COMPLETE_SILENCE_LENGTH_MILLIS, 800L)
        }
    }

    private val restartRunnable = Runnable {
        if (isListeningSessionRequested && activeMode != "playback") {
            startListeningInternal()
        }
    }

    private fun startListeningInternal() {
        if (!isListeningSessionRequested || activeMode == "playback") return
        val intent = recognitionIntent ?: return

        try {
            if (speechRecognizer == null) {
                initSpeechRecognizer()
            }
            isRecognizing = true
            speechRecognizer?.startListening(intent)
            Log.d(TAG, "SpeechRecognizer started listening for $activeLocaleTag")
        } catch (e: Exception) {
            isRecognizing = false
            Log.e(TAG, "Error in speechRecognizer.startListening", e)
            scheduleRestart(350L)
        }
    }

    private fun scheduleRestart(delayMs: Long) {
        if (!isListeningSessionRequested || activeMode == "playback") return
        mainHandler.removeCallbacks(restartRunnable)
        mainHandler.postDelayed(restartRunnable, delayMs)
    }

    private fun stopListening(result: MethodChannel.Result? = null) {
        val wasPlayback = activeMode == "playback"
        isListeningSessionRequested = false
        isRecognizing = false
        sessionEpoch.incrementAndGet()
        errorCount = 0
        lastPartialText = ""
        lastFinalText = ""

        mainHandler.removeCallbacks(restartRunnable)
        mainHandler.post {
            try {
                speechRecognizer?.stopListening()
                speechRecognizer?.cancel()
            } catch (e: Exception) {
                Log.w(TAG, "Error stopping SpeechRecognizer", e)
            }

            if (wasPlayback) {
                pcmQueue.clear()
                decodeQueue.clear()
                resetPipelineRequested = true
                flushRequested = false
                pcmQueue.offer(PcmChunk(FloatArray(0), 0L))
            }
            result?.success(true)
        }
    }

    // ── RecognitionListener Callbacks (Engine 1: Native SpeechRecognizer) ──

    override fun onReadyForSpeech(params: Bundle?) {
        Log.d(TAG, "SpeechRecognizer: onReadyForSpeech")
        isRecognizing = true
        errorCount = 0
    }

    override fun onBeginningOfSpeech() {
        Log.d(TAG, "SpeechRecognizer: onBeginningOfSpeech")
        isRecognizing = true
    }

    override fun onRmsChanged(rmsdB: Float) {
        if (rmsdB > 0) {
            mainHandler.post {
                val normalized = (rmsdB / 10.0).coerceIn(0.0, 1.0)
                channel.invokeMethod("onRmsChanged", normalized)
            }
        }
    }

    override fun onBufferReceived(buffer: ByteArray?) {}

    override fun onEndOfSpeech() {
        Log.d(TAG, "SpeechRecognizer: onEndOfSpeech")
        isRecognizing = false
    }

    override fun onError(error: Int) {
        Log.w(TAG, "SpeechRecognizer onError: $error")
        isRecognizing = false
        if (!isListeningSessionRequested) return

        when (error) {
            SpeechRecognizer.ERROR_NO_MATCH,
            SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> {
                if (lastPartialText.isNotEmpty() && matchesSelectedLanguage(lastPartialText, "", activeLanguage)) {
                    val finalCandidate = lastPartialText
                    lastPartialText = ""
                    lastFinalText = finalCandidate
                    Log.d(TAG, "Finalizing partial on speech timeout: $finalCandidate")
                    mainHandler.post {
                        if (!isListeningSessionRequested || activeMode != "mic") return@post
                        channel.invokeMethod("onTranscription", mapOf(
                            "text" to finalCandidate,
                            "isFinal" to true,
                            "language" to (if (activeLanguage == "auto") "auto" else activeLanguage)
                        ))
                    }
                } else {
                    lastPartialText = ""
                }
                errorCount = 0
                scheduleRestart(100L)
            }
            SpeechRecognizer.ERROR_RECOGNIZER_BUSY,
            SpeechRecognizer.ERROR_CLIENT -> {
                errorCount++
                if (errorCount >= 3) {
                    errorCount = 0
                    initSpeechRecognizer()
                    scheduleRestart(400L)
                } else {
                    scheduleRestart(150L)
                }
            }
            SpeechRecognizer.ERROR_AUDIO -> {
                errorCount++
                if (errorCount >= 3) {
                    errorCount = 0
                    initSpeechRecognizer()
                    scheduleRestart(500L)
                } else {
                    scheduleRestart(250L)
                }
            }
            SpeechRecognizer.ERROR_NETWORK,
            SpeechRecognizer.ERROR_NETWORK_TIMEOUT -> {
                scheduleRestart(600L)
            }
            12, // ERROR_LANGUAGE_NOT_SUPPORTED
            13 -> { // ERROR_LANGUAGE_UNAVAILABLE (often thrown in offline mode without offline pack)
                if (activeProcessingMode == "local") {
                    notifyModelStatus(
                        status = "offline_speech_missing",
                        modelId = "android_offline_stt",
                        language = activeLanguage,
                        progress = 0.0,
                        message = "Offline microphone speech pack missing for ${activeLanguage.uppercase()}. Switch to Hybrid Mode or install offline speech data."
                    )
                }
                scheduleRestart(1200L)
            }
            else -> {
                scheduleRestart(200L)
            }
        }
    }

    override fun onResults(results: Bundle?) {
        isRecognizing = false
        errorCount = 0
        if (!isListeningSessionRequested || activeMode != "mic") return
        val matches = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
        if (!matches.isNullOrEmpty()) {
            val recognizedText = matches[0].trim()
            if (recognizedText.isNotEmpty() && matchesSelectedLanguage(recognizedText, "", activeLanguage)) {
                lastFinalText = recognizedText
                lastPartialText = ""
                Log.d(TAG, "Final Transcription (SpeechRecognizer): $recognizedText")
                mainHandler.post {
                    if (!isListeningSessionRequested || activeMode != "mic") return@post
                    channel.invokeMethod("onTranscription", mapOf(
                        "text" to recognizedText,
                        "isFinal" to true,
                        "language" to (if (activeLanguage == "auto") "auto" else activeLanguage)
                    ))
                }
            }
        }

        if (isListeningSessionRequested) {
            scheduleRestart(200L)
        }
    }

    override fun onPartialResults(partialResults: Bundle?) {
        if (!isListeningSessionRequested || activeMode != "mic") return
        val matches = partialResults?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
        if (!matches.isNullOrEmpty()) {
            val partialText = matches[0].trim()
            if (partialText.isNotEmpty() && partialText != lastPartialText &&
                matchesSelectedLanguage(partialText, "", activeLanguage)
            ) {
                lastPartialText = partialText
                Log.d(TAG, "Partial Transcription (SpeechRecognizer): $partialText")
                mainHandler.post {
                    if (!isListeningSessionRequested || activeMode != "mic") return@post
                    channel.invokeMethod("onTranscription", mapOf(
                        "text" to partialText,
                        "isFinal" to false,
                        "language" to (if (activeLanguage == "auto") "auto" else activeLanguage)
                    ))
                }
            }
        }
    }

    override fun onEvent(eventType: Int, params: Bundle?) {}

    // ── Engine 2: Sherpa-ONNX (Silero Neural VAD + Moonshine v2 / Dolphin / Omnilingual) ──

    private fun getModelsRootDir(): File {
        val dir = File(activity.filesDir, "sherpa-models")
        if (!dir.exists()) dir.mkdirs()
        return dir
    }

    private fun isModelInstalledOnDisk(modelId: String): Boolean {
        if (modelId == MODEL_MOONSHINE_TINY_EN) return true // Built into assets!
        val dir = File(getModelsRootDir(), modelId)
        val marker = File(dir, ".complete")
        return dir.exists() && marker.exists()
    }

    private fun getInstalledModelIds(): List<String> {
        val installed = mutableListOf(MODEL_MOONSHINE_TINY_EN)
        for (id in MODEL_DOWNLOAD_URLS.keys) {
            if (id != MODEL_MOONSHINE_TINY_EN && isModelInstalledOnDisk(id)) {
                installed.add(id)
            }
        }
        return installed
    }

    private fun deleteModelFromDisk(modelId: String): Boolean {
        return try {
            val dir = File(getModelsRootDir(), modelId)
            val ok = if (dir.exists()) dir.deleteRecursively() else true
            if (ok && modelId == MODEL_WHISPER_TINY_MULTI) {
                synchronized(sliLock) {
                    try {
                        spokenLanguageId?.release()
                    } catch (_: Exception) {}
                    spokenLanguageId = null
                }
            }
            if (ok && loadedModelId == modelId) {
                initDefaultRecognizerOnly()
            }
            ok
        } catch (e: Exception) {
            Log.e(TAG, "Error deleting model $modelId", e)
            false
        }
    }

    private fun notifyModelStatus(
        status: String,
        modelId: String,
        language: String,
        progress: Double = 0.0,
        message: String = ""
    ) {
        mainHandler.post {
            channel.invokeMethod("onModelStatus", mapOf(
                "status" to status,
                "modelId" to modelId,
                "language" to language,
                "progress" to progress,
                "message" to message
            ))
        }
    }

    private fun initDefaultSherpaInBackground() {
        if (isAsrInitializing) return
        isAsrInitializing = true
        Thread({
            try {
                ensureDenoiserInitialized()
                ensureSileroVadInitialized()
                initDefaultRecognizerOnly()
                ensureLanguageIdentifierInitialized()
                mainHandler.post {
                    channel.invokeMethod("onModelLoaded", true)
                }
            } catch (t: Throwable) {
                Log.e(TAG, "Error initializing Sherpa-ONNX from assets", t)
            } finally {
                isAsrInitializing = false
            }
        }, "VerbLive-SherpaInit").start()
    }

    private fun ensureSileroVadInitialized() {
        synchronized(modelInitLock) {
            synchronized(vadLock) {
                if (vad == null) {
                    val sileroConfig = SileroVadModelConfig(
                        model = SILERO_VAD_ASSET,
                        threshold = 0.34f,
                        minSilenceDuration = 0.32f,
                        minSpeechDuration = 0.18f,
                        windowSize = VAD_WINDOW_SIZE,
                        maxSpeechDuration = 6.5f
                    )
                    val vadConfig = VadModelConfig(
                        sileroVadModelConfig = sileroConfig,
                        sampleRate = SAMPLE_RATE,
                        numThreads = 1,
                        provider = "cpu",
                        debug = false
                    )
                    vad = Vad(assetManager = activity.assets, config = vadConfig)
                    Log.d(TAG, "Silero Neural VAD initialized (thr=0.34, minSil=0.32s, minSp=0.18s)")
                }
            }
        }
    }

    private fun ensureDenoiserInitialized() {
        synchronized(modelInitLock) {
            synchronized(denoiserLock) {
                if (offlineDenoiser == null) {
                    try {
                        val gtcrnCfg = OfflineSpeechDenoiserGtcrnModelConfig(
                            model = GTCRN_DENOISER_ASSET
                        )
                        val modelCfg = OfflineSpeechDenoiserModelConfig(
                            gtcrn = gtcrnCfg,
                            numThreads = 2,
                            debug = false,
                            provider = "cpu"
                        )
                        val cfg = OfflineSpeechDenoiserConfig(model = modelCfg)
                        offlineDenoiser = OfflineSpeechDenoiser(
                            assetManager = activity.assets,
                            config = cfg
                        )
                        Log.d(TAG, "GTCRN Neural Speech Denoiser initialized ($GTCRN_DENOISER_ASSET)")
                    } catch (t: Throwable) {
                        Log.w(TAG, "GTCRN denoiser init unavailable, continuing cleanly: ${t.message}")
                        offlineDenoiser = null
                    }
                }
            }
        }
    }

    private fun computeRms(samples: FloatArray): Float {
        if (samples.isEmpty()) return 0f
        var sumSq = 0.0
        for (s in samples) {
            sumSq += s * s
        }
        return sqrt(sumSq / samples.size).toFloat()
    }

    private fun denoiseSpeechSegment(samples: FloatArray): FloatArray {
        if (samples.isEmpty()) return samples
        return synchronized(denoiserLock) {
            val denoiser = offlineDenoiser ?: return@synchronized samples
            try {
                // Pad tail cleanly so STFT frames do not attenuate end-of-utterance syllables
                val padded = FloatArray(samples.size + 1600)
                System.arraycopy(samples, 0, padded, 0, samples.size)
                val denoised = denoiser.run(padded, SAMPLE_RATE)
                val out = denoised.samples
                if (out.size >= samples.size && denoised.sampleRate == SAMPLE_RATE) {
                    val trimmed = out.copyOf(samples.size)
                    val rawRms = computeRms(samples)
                    val outRms = computeRms(trimmed)
                    if (outRms.isNaN() || (rawRms > 0.005f && outRms < rawRms * 0.25f)) {
                        return@synchronized samples
                    }
                    // Gentle 85% denoised + 15% dry blend retains fricative consonant crispness
                    val blended = FloatArray(samples.size)
                    for (i in samples.indices) {
                        val v = trimmed[i] * 0.85f + samples[i] * 0.15f
                        blended[i] = if (v.isNaN()) samples[i] else v
                    }
                    blended
                } else {
                    samples
                }
            } catch (t: Throwable) {
                Log.w(TAG, "GTCRN denoise skipped: ${t.message}")
                samples
            }
        }
    }

    /**
     * Normalizes per-utterance amplitude before ASR frontend so quiet playback segments
     * stay cleanly in the neural acoustic sweet spot without clipping peaks.
     */
    private fun normalizeSamplesForAsr(samples: FloatArray): FloatArray {
        if (samples.isEmpty()) return samples
        var sumSq = 0.0
        var peak = 0f
        for (s in samples) {
            sumSq += s * s
            val a = kotlin.math.abs(s)
            if (a > peak) peak = a
        }
        val rms = sqrt(sumSq / samples.size).toFloat()
        if (rms < 0.0015f || peak < 0.004f) return samples

        val desiredGain = (0.085f / rms).coerceIn(0.8f, 8.0f)
        val safePeakGain = (0.88f / peak).coerceAtMost(8.0f)
        val gain = minOf(desiredGain, safePeakGain)
        if (kotlin.math.abs(gain - 1.0f) < 0.05f) return samples

        val out = FloatArray(samples.size)
        for (i in samples.indices) {
            val v = samples[i] * gain
            out[i] = if (kotlin.math.abs(v) > 0.90f) kotlin.math.tanh(v.toDouble()).toFloat() else v
        }
        return out
    }

    private fun ensureLanguageIdentifierInitialized() {
        synchronized(sliLock) {
            if (spokenLanguageId != null) return
        }
        if (!isModelInstalledOnDisk(MODEL_WHISPER_TINY_MULTI)) return
        try {
            val root = findModelRoot(File(getModelsRootDir(), MODEL_WHISPER_TINY_MULTI))
            val enc = findMatchingFile(root, listOf("tiny-encoder.int8.onnx", "encoder.int8.onnx", "tiny-encoder.onnx"))
            val dec = findMatchingFile(root, listOf("tiny-decoder.int8.onnx", "decoder.int8.onnx", "tiny-decoder.onnx"))
            if (enc != null && dec != null) {
                val cfg = SpokenLanguageIdentificationConfig(
                    whisper = SpokenLanguageIdentificationWhisperConfig(
                        encoder = enc.absolutePath,
                        decoder = dec.absolutePath
                    ),
                    numThreads = 2,
                    debug = false,
                    provider = "cpu"
                )
                val sli = SpokenLanguageIdentification(assetManager = null, config = cfg)
                synchronized(sliLock) {
                    spokenLanguageId?.release()
                    spokenLanguageId = sli
                }
                Log.d(TAG, "SpokenLanguageIdentification (Whisper Tiny) initialized")
            }
        } catch (t: Throwable) {
            Log.w(TAG, "SpokenLanguageIdentification init failed: ${t.message}")
        }
    }

    private fun initDefaultRecognizerOnly(): Boolean {
        synchronized(modelInitLock) {
            synchronized(recLock) {
                if (loadedModelId == MODEL_MOONSHINE_TINY_EN && offlineRecognizer != null) {
                    return true
                }
            }
            return try {
                val threads = Runtime.getRuntime().availableProcessors().coerceIn(2, 4)
                val modelConfig = OfflineModelConfig(
                    moonshine = OfflineMoonshineModelConfig(
                        encoder = "$BUNDLED_MOONSHINE_EN_ASSET/encoder_model.ort",
                        mergedDecoder = "$BUNDLED_MOONSHINE_EN_ASSET/decoder_model_merged.ort"
                    ),
                    tokens = "$BUNDLED_MOONSHINE_EN_ASSET/tokens.txt",
                    numThreads = threads,
                    provider = "cpu",
                    debug = false
                )
                val recConfig = OfflineRecognizerConfig(
                    featConfig = FeatureConfig(sampleRate = SAMPLE_RATE, featureDim = 80),
                    modelConfig = modelConfig,
                    decodingMethod = "greedy_search"
                )
                val rec = OfflineRecognizer(assetManager = activity.assets, config = recConfig)
                synchronized(recLock) {
                    offlineRecognizer?.release()
                    offlineRecognizer = rec
                    loadedModelId = MODEL_MOONSHINE_TINY_EN
                }
                resetPipelineRequested = true
                Log.d(TAG, "Bundled Moonshine Tiny EN v2 (INT8) initialized ($threads threads)")
                true
            } catch (t: Throwable) {
                Log.e(TAG, "Failed to initialize bundled Moonshine Tiny EN", t)
                false
            }
        }
    }

    private fun preferredModelForLanguage(langCode: String): String {
        return when (langCode.lowercase()) {
            "en" -> {
                when {
                    isModelInstalledOnDisk(MODEL_PARAKEET_06B_EN) -> MODEL_PARAKEET_06B_EN
                    isModelInstalledOnDisk(MODEL_PARAKEET_06B_V3) -> MODEL_PARAKEET_06B_V3
                    isModelInstalledOnDisk(MODEL_SENSE_VOICE_MULTI) -> MODEL_SENSE_VOICE_MULTI
                    isModelInstalledOnDisk(MODEL_MOONSHINE_BASE_EN) -> MODEL_MOONSHINE_BASE_EN
                    isModelInstalledOnDisk(MODEL_PARAKEET_110M_EN) -> MODEL_PARAKEET_110M_EN
                    isModelInstalledOnDisk(MODEL_WHISPER_SMALL_MULTI) -> MODEL_WHISPER_SMALL_MULTI
                    isModelInstalledOnDisk(MODEL_WHISPER_BASE_MULTI) -> MODEL_WHISPER_BASE_MULTI
                    else -> MODEL_MOONSHINE_TINY_EN
                }
            }
            "auto" -> {
                when {
                    isModelInstalledOnDisk(MODEL_PARAKEET_06B_V3) -> MODEL_PARAKEET_06B_V3
                    isModelInstalledOnDisk(MODEL_SENSE_VOICE_MULTI) -> MODEL_SENSE_VOICE_MULTI
                    isModelInstalledOnDisk(MODEL_WHISPER_SMALL_MULTI) -> MODEL_WHISPER_SMALL_MULTI
                    isModelInstalledOnDisk(MODEL_OMNILINGUAL_300M) -> MODEL_OMNILINGUAL_300M
                    isModelInstalledOnDisk(MODEL_WHISPER_BASE_MULTI) -> MODEL_WHISPER_BASE_MULTI
                    isModelInstalledOnDisk(MODEL_WHISPER_TINY_MULTI) -> MODEL_WHISPER_TINY_MULTI
                    else -> MODEL_MOONSHINE_TINY_EN
                }
            }
            "ja" -> {
                when {
                    isModelInstalledOnDisk(MODEL_MOONSHINE_BASE_JA) -> MODEL_MOONSHINE_BASE_JA
                    isModelInstalledOnDisk(MODEL_SENSE_VOICE_MULTI) -> MODEL_SENSE_VOICE_MULTI
                    isModelInstalledOnDisk(MODEL_MOONSHINE_TINY_JA) -> MODEL_MOONSHINE_TINY_JA
                    isModelInstalledOnDisk(MODEL_WHISPER_SMALL_MULTI) -> MODEL_WHISPER_SMALL_MULTI
                    isModelInstalledOnDisk(MODEL_OMNILINGUAL_300M) -> MODEL_OMNILINGUAL_300M
                    isModelInstalledOnDisk(MODEL_WHISPER_BASE_MULTI) -> MODEL_WHISPER_BASE_MULTI
                    isModelInstalledOnDisk(MODEL_WHISPER_TINY_MULTI) -> MODEL_WHISPER_TINY_MULTI
                    isModelInstalledOnDisk(MODEL_DOLPHIN_MULTI) -> MODEL_DOLPHIN_MULTI
                    else -> MODEL_MOONSHINE_BASE_JA
                }
            }
            "ko" -> {
                when {
                    isModelInstalledOnDisk(MODEL_SENSE_VOICE_MULTI) -> MODEL_SENSE_VOICE_MULTI
                    isModelInstalledOnDisk(MODEL_MOONSHINE_TINY_KO) -> MODEL_MOONSHINE_TINY_KO
                    isModelInstalledOnDisk(MODEL_WHISPER_SMALL_MULTI) -> MODEL_WHISPER_SMALL_MULTI
                    isModelInstalledOnDisk(MODEL_OMNILINGUAL_300M) -> MODEL_OMNILINGUAL_300M
                    isModelInstalledOnDisk(MODEL_WHISPER_BASE_MULTI) -> MODEL_WHISPER_BASE_MULTI
                    isModelInstalledOnDisk(MODEL_WHISPER_TINY_MULTI) -> MODEL_WHISPER_TINY_MULTI
                    isModelInstalledOnDisk(MODEL_DOLPHIN_MULTI) -> MODEL_DOLPHIN_MULTI
                    else -> MODEL_MOONSHINE_TINY_KO
                }
            }
            "hi", "ta", "te" -> {
                when {
                    isModelInstalledOnDisk(MODEL_OMNILINGUAL_300M) -> MODEL_OMNILINGUAL_300M
                    isModelInstalledOnDisk(MODEL_WHISPER_SMALL_MULTI) -> MODEL_WHISPER_SMALL_MULTI
                    isModelInstalledOnDisk(MODEL_DOLPHIN_MULTI) -> MODEL_DOLPHIN_MULTI
                    isModelInstalledOnDisk(MODEL_WHISPER_BASE_MULTI) -> MODEL_WHISPER_BASE_MULTI
                    isModelInstalledOnDisk(MODEL_WHISPER_TINY_MULTI) -> MODEL_WHISPER_TINY_MULTI
                    else -> MODEL_DOLPHIN_MULTI
                }
            }
            "kn" -> {
                when {
                    isModelInstalledOnDisk(MODEL_OMNILINGUAL_300M) -> MODEL_OMNILINGUAL_300M
                    isModelInstalledOnDisk(MODEL_WHISPER_SMALL_MULTI) -> MODEL_WHISPER_SMALL_MULTI
                    isModelInstalledOnDisk(MODEL_WHISPER_BASE_MULTI) -> MODEL_WHISPER_BASE_MULTI
                    else -> MODEL_OMNILINGUAL_300M
                }
            }
            else -> MODEL_MOONSHINE_TINY_EN
        }
    }

    private fun ensureModelForLanguage(langCode: String, autoDownloadIfMissing: Boolean) {
        ensureDenoiserInitialized()
        ensureSileroVadInitialized()
        ensureLanguageIdentifierInitialized()
        val targetModelId = preferredModelForLanguage(langCode)
        val needsLangHintReload =
            (targetModelId.contains("whisper") || targetModelId.contains("sense_voice")) &&
                loadedRecognizerLanguage != langCode

        synchronized(recLock) {
            if (loadedModelId == targetModelId && offlineRecognizer != null && !needsLangHintReload) {
                resetPipelineRequested = true
                notifyModelStatus("ready", targetModelId, langCode, 1.0)
                return
            }
        }

        if (targetModelId == MODEL_MOONSHINE_TINY_EN) {
            initDefaultRecognizerOnly()
            notifyModelStatus("ready", MODEL_MOONSHINE_TINY_EN, langCode, 1.0)
            return
        }

        val modelDir = File(getModelsRootDir(), targetModelId)
        if (isModelInstalledOnDisk(targetModelId)) {
            if (loadCustomModelDirectory(modelDir, targetModelId)) {
                if (targetModelId == MODEL_WHISPER_TINY_MULTI) {
                    ensureLanguageIdentifierInitialized()
                }
                notifyModelStatus("ready", targetModelId, langCode, 1.0)
                return
            }
        }

        if (!autoDownloadIfMissing) {
            return
        }

        // Auto-download language model so Tamil / Hindi / Telugu / Kannada / Japanese / Korean playback works cleanly!
        notifyModelStatus(
            status = "downloading",
            modelId = targetModelId,
            language = langCode,
            progress = 0.0,
            message = "Downloading AI speech model for ${langCode.uppercase()}..."
        )
        val ok = downloadAndInstallModel(targetModelId, null)
        if (ok && loadCustomModelDirectory(modelDir, targetModelId)) {
            if (targetModelId == MODEL_WHISPER_TINY_MULTI) {
                ensureLanguageIdentifierInitialized()
            }
            notifyModelStatus("ready", targetModelId, langCode, 1.0)
        } else {
            notifyModelStatus(
                status = "error",
                modelId = targetModelId,
                language = langCode,
                progress = 0.0,
                message = "Could not download ${langCode.uppercase()} speech model. Check internet connection."
            )
        }
    }

    private fun findTokensFileInDir(dir: File): File? {
        val exact = File(dir, "tokens.txt")
        if (exact.exists()) return exact
        return dir.listFiles()?.firstOrNull { it.isFile && it.name.endsWith("tokens.txt") }
    }

    private fun findMatchingFile(dir: File, names: List<String>): File? {
        for (name in names) {
            val f = File(dir, name)
            if (f.exists()) return f
        }
        return null
    }

    private fun findModelRoot(dir: File, depth: Int = 0): File {
        if (findTokensFileInDir(dir) != null) return dir
        if (depth >= 2) return dir
        val subDirs = dir.listFiles { f -> f.isDirectory } ?: return dir
        for (sub in subDirs) {
            val found = findModelRoot(sub, depth + 1)
            if (findTokensFileInDir(found) != null) return found
        }
        return dir
    }

    private fun loadCustomModelDirectory(rawDir: File, modelId: String): Boolean {
        synchronized(modelInitLock) {
            return try {
                val dir = findModelRoot(rawDir)
                val tokensFile = findTokensFileInDir(dir)
                if (tokensFile == null || !tokensFile.exists()) {
                    Log.e(TAG, "tokens.txt missing in ${dir.absolutePath}")
                    return false
                }

                val threads = Runtime.getRuntime().availableProcessors().coerceIn(2, 4)
                val encoderOrt = File(dir, "encoder_model.ort")
                val mergedDecoderOrt = File(dir, "decoder_model_merged.ort")
                val whisperEnc = findMatchingFile(dir, listOf(
                    "small-encoder.int8.onnx", "base-encoder.int8.onnx", "tiny-encoder.int8.onnx", "encoder.int8.onnx",
                    "small-encoder.onnx", "base-encoder.onnx", "tiny-encoder.onnx", "encoder.onnx"
                ))
                val whisperDec = findMatchingFile(dir, listOf(
                    "small-decoder.int8.onnx", "base-decoder.int8.onnx", "tiny-decoder.int8.onnx", "decoder.int8.onnx",
                    "small-decoder.onnx", "base-decoder.onnx", "tiny-decoder.onnx", "decoder.onnx"
                ))
                val transEnc = findMatchingFile(dir, listOf("encoder.int8.onnx", "encoder.onnx"))
                val transDec = findMatchingFile(dir, listOf("decoder.int8.onnx", "decoder.onnx"))
                val transJoiner = findMatchingFile(dir, listOf("joiner.int8.onnx", "joiner.onnx"))
                val modelInt8 = File(dir, "model.int8.onnx")
                val modelOnnx = File(dir, "model.onnx")

                val explicitLang = if (activeLanguage != "auto" && activeLanguage.isNotBlank()) activeLanguage else ""

                val modelConfig: OfflineModelConfig = when {
                    modelId.contains("whisper") && whisperEnc != null && whisperDec != null -> {
                        OfflineModelConfig(
                            whisper = OfflineWhisperModelConfig(
                                encoder = whisperEnc.absolutePath,
                                decoder = whisperDec.absolutePath,
                                language = explicitLang,
                                task = "transcribe",
                                tailPaddings = 1600
                            ),
                            tokens = tokensFile.absolutePath,
                            numThreads = threads,
                            provider = "cpu",
                            debug = false
                        )
                    }
                    transEnc != null && transDec != null && transJoiner != null -> {
                        OfflineModelConfig(
                            transducer = OfflineTransducerModelConfig(
                                encoder = transEnc.absolutePath,
                                decoder = transDec.absolutePath,
                                joiner = transJoiner.absolutePath
                            ),
                            modelType = "nemo_transducer",
                            tokens = tokensFile.absolutePath,
                            numThreads = threads,
                            provider = "cpu",
                            debug = false
                        )
                    }
                    modelId.contains("sense_voice") -> {
                        val m = if (modelInt8.exists()) modelInt8 else modelOnnx
                        if (!m.exists()) return false
                        val svLang = if (explicitLang in setOf("en", "ja", "ko")) explicitLang else ""
                        OfflineModelConfig(
                            senseVoice = OfflineSenseVoiceModelConfig(
                                model = m.absolutePath,
                                language = svLang,
                                useInverseTextNormalization = true
                            ),
                            tokens = tokensFile.absolutePath,
                            numThreads = threads,
                            provider = "cpu",
                            debug = false
                        )
                    }
                    encoderOrt.exists() && mergedDecoderOrt.exists() -> {
                        OfflineModelConfig(
                            moonshine = OfflineMoonshineModelConfig(
                                encoder = encoderOrt.absolutePath,
                                mergedDecoder = mergedDecoderOrt.absolutePath
                            ),
                            tokens = tokensFile.absolutePath,
                            numThreads = threads,
                            provider = "cpu",
                            debug = false
                        )
                    }
                    modelId.contains("parakeet") || modelId.contains("nemo") -> {
                        val m = if (modelInt8.exists()) modelInt8 else modelOnnx
                        if (!m.exists()) return false
                        OfflineModelConfig(
                            nemo = OfflineNemoEncDecCtcModelConfig(model = m.absolutePath),
                            tokens = tokensFile.absolutePath,
                            numThreads = threads,
                            provider = "cpu",
                            debug = false
                        )
                    }
                    modelId.contains("omnilingual") -> {
                        val m = if (modelInt8.exists()) modelInt8 else modelOnnx
                        if (!m.exists()) return false
                        OfflineModelConfig(
                            omnilingual = OfflineOmnilingualAsrCtcModelConfig(model = m.absolutePath),
                            tokens = tokensFile.absolutePath,
                            numThreads = threads,
                            provider = "cpu",
                            debug = false
                        )
                    }
                    else -> {
                        val m = if (modelInt8.exists()) modelInt8 else modelOnnx
                        if (!m.exists()) return false
                        OfflineModelConfig(
                            dolphin = OfflineDolphinModelConfig(model = m.absolutePath),
                            tokens = tokensFile.absolutePath,
                            numThreads = threads,
                            provider = "cpu",
                            debug = false
                        )
                    }
                }

                val recConfig = OfflineRecognizerConfig(
                    featConfig = FeatureConfig(sampleRate = SAMPLE_RATE, featureDim = 80),
                    modelConfig = modelConfig,
                    decodingMethod = "greedy_search"
                )
                val rec = OfflineRecognizer(assetManager = null, config = recConfig)
                synchronized(recLock) {
                    offlineRecognizer?.release()
                    offlineRecognizer = rec
                    loadedModelId = modelId
                    loadedRecognizerLanguage = activeLanguage
                }
                resetPipelineRequested = true
                Log.d(TAG, "Loaded Sherpa-ONNX model '$modelId' from ${dir.absolutePath} ($threads threads)")
                mainHandler.post {
                    channel.invokeMethod("onModelLoaded", true)
                }
                true
            } catch (t: Throwable) {
                Log.e(TAG, "Failed to load model $modelId from ${rawDir.absolutePath}", t)
                false
            }
        }
    }

    private fun openHttpConnectionFollowingRedirects(initialUrl: String): HttpURLConnection {
        var currentUrl = initialUrl
        var redirects = 0
        while (redirects < 10) {
            val conn = (URL(currentUrl).openConnection() as HttpURLConnection).apply {
                connectTimeout = 30000
                readTimeout = 90000
                instanceFollowRedirects = false
                setRequestProperty("User-Agent", "VerbLive/1.0 (Android)")
                setRequestProperty("Accept-Encoding", "identity")
            }
            val code = conn.responseCode
            if (code in 301..303 || code == 307 || code == 308) {
                val location = conn.getHeaderField("Location")
                conn.disconnect()
                if (location.isNullOrBlank()) {
                    throw java.io.IOException("Redirect $code without Location header from $currentUrl")
                }
                currentUrl = java.net.URI(currentUrl).resolve(location).toString()
                redirects++
                continue
            }
            if (code !in 200..299) {
                conn.disconnect()
                throw java.io.IOException("HTTP $code downloading $currentUrl")
            }
            return conn
        }
        throw java.io.IOException("Too many HTTP redirects downloading $initialUrl")
    }

    private fun downloadSingleFileWithRetry(
        urlStr: String,
        destFile: File,
        expectedBytes: Long,
        onBytesDelta: (Long) -> Unit
    ) {
        if (destFile.exists() && expectedBytes > 0 && destFile.length() == expectedBytes) {
            onBytesDelta(expectedBytes)
            return
        }

        val tempFile = File(destFile.parentFile, "${destFile.name}.tmp")
        var lastError: Throwable? = null
        for (attempt in 1..3) {
            var writtenThisAttempt = 0L
            try {
                if (tempFile.exists()) tempFile.delete()
                val conn = openHttpConnectionFollowingRedirects(urlStr)
                try {
                    conn.inputStream.use { input ->
                        FileOutputStream(tempFile).use { output ->
                            val buf = ByteArray(32768)
                            var read: Int
                            while (input.read(buf).also { read = it } != -1) {
                                output.write(buf, 0, read)
                                writtenThisAttempt += read
                                onBytesDelta(read.toLong())
                            }
                            output.fd.sync()
                        }
                    }
                } finally {
                    conn.disconnect()
                }

                val actualSize = tempFile.length()
                if (actualSize <= 0L || (expectedBytes > 0 && actualSize != expectedBytes)) {
                    throw java.io.IOException(
                        "Incomplete file ${destFile.name}: got $actualSize bytes, expected $expectedBytes"
                    )
                }
                if (destFile.exists()) destFile.delete()
                if (!tempFile.renameTo(destFile)) {
                    tempFile.copyTo(destFile, overwrite = true)
                    tempFile.delete()
                }
                return
            } catch (t: Throwable) {
                if (writtenThisAttempt > 0) {
                    onBytesDelta(-writtenThisAttempt)
                }
                tempFile.delete()
                lastError = t
                Log.w(TAG, "Attempt $attempt failed for $urlStr: ${t.message}")
                if (attempt < 3) {
                    try {
                        Thread.sleep(1000L * attempt)
                    } catch (_: InterruptedException) {
                        break
                    }
                }
            }
        }
        throw lastError ?: java.io.IOException("Failed downloading $urlStr")
    }

    private fun reportModelDownloadProgress(
        modelId: String,
        progress: Double,
        message: String,
        error: String? = null
    ) {
        mainHandler.post {
            val payload = mutableMapOf<String, Any>(
                "modelId" to modelId,
                "progress" to progress
            )
            if (error != null) {
                payload["error"] = error
            }
            channel.invokeMethod("onModelDownloadProgress", payload)
        }
        notifyModelStatus(
            status = if (error != null) "error" else "downloading",
            modelId = modelId,
            language = activeLanguage,
            progress = progress,
            message = error ?: message
        )
    }

    private fun downloadDirectModelFiles(
        modelId: String,
        specs: List<ModelFileSpec>,
        targetDir: File
    ) {
        val totalBytes = specs.sumOf { it.expectedBytes.coerceAtLeast(1L) }.coerceAtLeast(1L)
        var downloadedTotal = 0L
        var lastReportedPct = -1
        var lastReportTime = 0L

        for (spec in specs) {
            val destFile = File(targetDir, spec.fileName)
            destFile.parentFile?.mkdirs()
            downloadSingleFileWithRetry(
                urlStr = spec.url,
                destFile = destFile,
                expectedBytes = spec.expectedBytes
            ) { delta ->
                downloadedTotal = (downloadedTotal + delta).coerceAtLeast(0L)
                val progress = (downloadedTotal.toDouble() / totalBytes.toDouble()).coerceIn(0.01, 0.96)
                val pct = (progress * 100).toInt()
                val now = System.currentTimeMillis()
                if (pct != lastReportedPct && (pct % 2 == 0 || now - lastReportTime >= 350L)) {
                    lastReportedPct = pct
                    lastReportTime = now
                    reportModelDownloadProgress(
                        modelId = modelId,
                        progress = progress,
                        message = "Downloading AI speech model... $pct%"
                    )
                }
            }
        }
    }

    private fun downloadAndExtractTarBz2(
        modelId: String,
        urlStr: String,
        targetDir: File
    ) {
        val tempArchive = File(activity.cacheDir, "dl_$modelId.tar.bz2")
        try {
            if (tempArchive.exists()) tempArchive.delete()
            val conn = openHttpConnectionFollowingRedirects(urlStr)
            val totalBytes = conn.contentLengthLong.coerceAtLeast(1L)
            var downloaded = 0L
            var lastReportedPct = -1

            try {
                conn.inputStream.use { input ->
                    FileOutputStream(tempArchive).use { output ->
                        val buf = ByteArray(32768)
                        var read: Int
                        while (input.read(buf).also { read = it } != -1) {
                            output.write(buf, 0, read)
                            downloaded += read
                            val progress = if (conn.contentLengthLong > 0) {
                                (downloaded.toDouble() / totalBytes.toDouble()).coerceIn(0.01, 0.88)
                            } else {
                                (0.05 + (downloaded.toDouble() / (downloaded + 50_000_000.0)) * 0.80)
                            }
                            val pct = (progress * 100).toInt()
                            if (pct != lastReportedPct && pct % 3 == 0) {
                                lastReportedPct = pct
                                reportModelDownloadProgress(
                                    modelId = modelId,
                                    progress = progress,
                                    message = "Downloading AI speech archive... $pct%"
                                )
                            }
                        }
                    }
                }
            } finally {
                conn.disconnect()
            }

            reportModelDownloadProgress(
                modelId = modelId,
                progress = 0.92,
                message = "Extracting AI speech model..."
            )

            // Extract .tar.bz2 into targetDir (flatten top-level folder inside archive)
            BufferedInputStream(FileInputStream(tempArchive), 65536).use { bis ->
                BZip2CompressorInputStream(bis, true).use { bzIn ->
                    TarArchiveInputStream(bzIn).use { tarIn ->
                        var entry = tarIn.nextEntry
                        val copyBuf = ByteArray(65536)
                        while (entry != null) {
                            if (!entry.isDirectory) {
                                val rawName = entry.name
                                val relName = rawName.substringAfter('/', rawName)
                                val skipWhisperFp32 = modelId == MODEL_WHISPER_TINY_MULTI &&
                                    relName.endsWith(".onnx") && !relName.endsWith(".int8.onnx")
                                if (relName.isNotEmpty() && !relName.startsWith("test_wavs/") && !skipWhisperFp32) {
                                    val destFile = File(targetDir, relName)
                                    val canonicalDest = destFile.canonicalPath
                                    val canonicalTarget = targetDir.canonicalPath
                                    if (canonicalDest.startsWith(canonicalTarget + File.separator)) {
                                        destFile.parentFile?.mkdirs()
                                        FileOutputStream(destFile).use { fos ->
                                            var r: Int
                                            while (tarIn.read(copyBuf).also { r = it } != -1) {
                                                fos.write(copyBuf, 0, r)
                                            }
                                        }
                                    }
                                }
                            }
                            entry = tarIn.nextEntry
                        }
                    }
                }
            }
        } finally {
            tempArchive.delete()
        }
    }

    private fun formatDownloadError(t: Throwable): String {
        val raw = t.message?.takeIf { it.isNotBlank() } ?: t::class.java.simpleName
        return when {
            t is java.net.UnknownHostException -> "No internet connection or DNS lookup failed."
            t is java.net.SocketTimeoutException -> "Download timed out. Check network stability and retry."
            raw.contains("HTTP 404") -> "Model file unavailable on server (404)."
            raw.contains("Insufficient", ignoreCase = true) -> raw
            else -> "Download failed: $raw"
        }
    }

    private fun downloadAndInstallModel(modelId: String, overrideUrl: String?): Boolean {
        val specs = if (overrideUrl == null) MODEL_HF_FILE_SPECS[modelId] else null
        val fallbackUrl = overrideUrl ?: MODEL_DOWNLOAD_URLS[modelId]
        if (specs == null && fallbackUrl == null) {
            reportModelDownloadProgress(modelId, 0.0, "", "Unknown model ID: $modelId")
            return false
        }

        if (!activeDownloadIds.add(modelId)) {
            Log.w(TAG, "Download already active for $modelId")
            return false
        }

        val targetDir = File(getModelsRootDir(), modelId)
        val markerFile = File(targetDir, ".complete")

        return try {
            if (targetDir.exists() && !markerFile.exists()) {
                // Keep completed .onnx/.ort/.txt files so direct retries resume cleanly, clean only stale archives/tmp
                targetDir.listFiles()?.forEach { child ->
                    if (child.name.endsWith(".tmp")) child.delete()
                }
            }
            targetDir.mkdirs()

            val expectedBytes = specs?.sumOf { it.expectedBytes } ?: 150_000_000L
            val usableBytes = targetDir.usableSpace
            if (usableBytes in 1L until (expectedBytes + 32L * 1024L * 1024L)) {
                val needMb = (expectedBytes + 32L * 1024L * 1024L) / (1024L * 1024L)
                throw java.io.IOException("Insufficient storage space (need ~${needMb} MB free)")
            }

            reportModelDownloadProgress(modelId, 0.02, "Connecting to model server...")

            var installed = false
            var primaryError: Throwable? = null
            if (specs != null) {
                try {
                    downloadDirectModelFiles(modelId, specs, targetDir)
                    installed = true
                } catch (t: Throwable) {
                    primaryError = t
                    Log.w(TAG, "Direct HF download failed for $modelId, trying GitHub fallback", t)
                }
            }

            if (!installed && fallbackUrl != null) {
                try {
                    // Clean partial direct files before extracting archive
                    targetDir.deleteRecursively()
                    targetDir.mkdirs()
                    downloadAndExtractTarBz2(modelId, fallbackUrl, targetDir)
                    installed = true
                } catch (t: Throwable) {
                    throw primaryError ?: t
                }
            }

            val resolvedRoot = findModelRoot(targetDir)
            if (findTokensFileInDir(resolvedRoot) == null) {
                throw java.io.IOException("Downloaded model is missing tokens.txt")
            }

            markerFile.writeText("v1")
            if (modelId == MODEL_WHISPER_TINY_MULTI) {
                ensureLanguageIdentifierInitialized()
            }
            mainHandler.post {
                channel.invokeMethod("onModelDownloadProgress", mapOf(
                    "modelId" to modelId,
                    "progress" to 1.0
                ))
            }
            notifyModelStatus("ready", modelId, activeLanguage, 1.0)
            true
        } catch (t: Throwable) {
            Log.e(TAG, "Failed downloading/installing model $modelId", t)
            if (!markerFile.exists()) {
                // Keep valid already-downloaded direct files? Clean if tar/corrupt to stay safe, or only clean .tmp
                targetDir.listFiles()?.forEach { f ->
                    if (f.name.endsWith(".tmp") || f.length() == 0L) f.delete()
                }
            }
            val friendlyError = formatDownloadError(t)
            reportModelDownloadProgress(modelId, 0.0, friendlyError, error = friendlyError)
            false
        } finally {
            activeDownloadIds.remove(modelId)
        }
    }

    /**
     * Non-blocking 16 kHz mono float enqueue called from AudioCaptureHandler capture thread
     * with monotonic 16 kHz stream sample offset for downstream timestamp sync.
     */
    fun feedAudioFloatData(samples: FloatArray, sampleOffset16k: Long = -1L) {
        if (!isListeningSessionRequested || samples.isEmpty() || activeMode != "playback") return

        val effectiveOffset = if (sampleOffset16k >= 0L) {
            sampleOffset16k
        } else {
            val cur = fallbackSampleCursor16k
            fallbackSampleCursor16k = cur + samples.size.toLong()
            cur
        }

        var sumSquares = 0.0
        for (s in samples) {
            sumSquares += s * s
        }
        val rms = sqrt(sumSquares / samples.size.coerceAtLeast(1))
        val rmsNorm = (rms * 5.0).coerceIn(0.0, 1.0)

        val now = System.currentTimeMillis()
        if (now - lastRmsNotifyTime >= 150L) {
            lastRmsNotifyTime = now
            mainHandler.post {
                channel.invokeMethod("onRmsChanged", rmsNorm)
            }
        }

        val chunk = PcmChunk(samples, effectiveOffset)
        if (!pcmQueue.offer(chunk)) {
            pcmQueue.poll() // drop oldest stale frame if backed up
            pcmQueue.offer(chunk)
        }
    }

    /**
     * Backward-compatible PCM 16-bit LE byte wrapper (16 kHz mono).
     */
    fun feedAudioData(buffer: ByteArray, bytesRead: Int) {
        if (bytesRead < 2) return
        val count = bytesRead / 2
        val floats = FloatArray(count)
        val shortBuf = ByteBuffer.wrap(buffer, 0, count * 2).order(ByteOrder.LITTLE_ENDIAN).asShortBuffer()
        for (i in 0 until count) {
            floats[i] = shortBuf.get(i).toFloat() / 32768.0f
        }
        feedAudioFloatData(floats, -1L)
    }

    private fun startAsrWorkerIfNeeded() {
        isWorkerRunning = true
        if (vadWorkerThread?.isAlive != true) {
            vadWorkerThread = Thread({
                runVadWorkerLoop()
            }, "VerbLive-VadWorker").apply {
                priority = Thread.NORM_PRIORITY + 2
                start()
            }
        }
        if (decodeWorkerThread?.isAlive != true) {
            decodeWorkerThread = Thread({
                runDecodeWorkerLoop()
            }, "VerbLive-DecodeWorker").apply {
                priority = Thread.NORM_PRIORITY + 1
                start()
            }
        }
    }

    private fun stopAsrWorker() {
        isWorkerRunning = false
        pcmQueue.clear()
        pcmQueue.offer(PcmChunk(FloatArray(0), -1L, isStopPill = true))
        decodeQueue.clear()
        decodeQueue.offer(DecodeTask(FloatArray(0), -1, -1, isFinal = false, stopPill = true))
        try {
            vadWorkerThread?.join(500)
        } catch (_: Exception) {}
        try {
            decodeWorkerThread?.join(500)
        } catch (_: Exception) {}
        vadWorkerThread = null
        decodeWorkerThread = null
    }

    private fun hasSpeechEnergy(samples: FloatArray): Boolean {
        if (samples.isEmpty()) return false
        var sumSq = 0.0
        var peak = 0f
        for (s in samples) {
            sumSq += s * s
            val a = kotlin.math.abs(s)
            if (a > peak) peak = a
        }
        val rms = sqrt(sumSq / samples.size).toFloat()
        return rms >= 0.003f && peak >= 0.01f
    }

    private fun padUtteranceForAsr(
        coreSamples: FloatArray,
        leadingPreRoll: FloatArray,
        tailSamples: Int = 3200
    ): FloatArray {
        val preLen = minOf(3200, leadingPreRoll.size)
        val out = FloatArray(preLen + coreSamples.size + tailSamples)
        if (preLen > 0) {
            System.arraycopy(leadingPreRoll, leadingPreRoll.size - preLen, out, 0, preLen)
        }
        System.arraycopy(coreSamples, 0, out, preLen, coreSamples.size)
        return out
    }

    private fun enqueueFinalDecodeTask(task: DecodeTask) {
        if (decodeQueue.offer(task)) return
        // Drop oldest non-final partial first so final utterances are preserved
        val partial = decodeQueue.firstOrNull { !it.isFinal }
        if (partial != null) {
            decodeQueue.remove(partial)
        } else {
            decodeQueue.poll()
        }
        decodeQueue.offer(task)
    }

    private fun runVadWorkerLoop() {
        Log.d(TAG, "Sherpa-ONNX Silero VAD overlapping segment worker started")
        val vadPending = FloatAccumulator(SAMPLE_RATE * 2)
        val preRollRing = FloatAccumulator(VAD_PRE_ROLL_SAMPLES + 1024)
        val inSpeechAcc = FloatAccumulator(SAMPLE_RATE * 10)
        var pendingFinalPreRoll = FloatArray(0)
        var wasSpeechDetected = false
        var hasOverlapRolled = false
        var lastPartialSubmitMs = 0L
        var vadPendingStartSample = 0L
        var speechSegStartSample = 0L
        var currentOverlapMs = 0

        fun submitOverlappingWindowIfReady(frameEndSample: Long) {
            if (inSpeechAcc.size < TARGET_OVERLAP_SEGMENT_SAMPLES) return
            val segSamples = inSpeechAcc.toFloatArray()
            val curSession = sessionEpoch.get()
            if (hasSpeechEnergy(segSamples)) {
                val finalEpoch = utteranceEpoch.incrementAndGet()
                val startMs = (speechSegStartSample * 1000L) / SAMPLE_RATE
                val endMs = (frameEndSample * 1000L) / SAMPLE_RATE
                val paddedSeg = padUtteranceForAsr(segSamples, FloatArray(0), tailSamples = 1600)
                enqueueFinalDecodeTask(
                    DecodeTask(
                        samples = paddedSeg,
                        epoch = finalEpoch,
                        sessionId = curSession,
                        isFinal = true,
                        startMs = startMs,
                        endMs = endMs,
                        overlapMs = currentOverlapMs,
                        preRollMs = 0
                    )
                )
            }
            // Carry trailing 0.5s (8,000 samples) as overlap prefix into the next small segment
            val dropCount = inSpeechAcc.size - SEGMENT_OVERLAP_SAMPLES
            if (dropCount > 0) {
                inSpeechAcc.consumePrefix(dropCount)
            }
            speechSegStartSample = (frameEndSample - SEGMENT_OVERLAP_SAMPLES).coerceAtLeast(0L)
            currentOverlapMs = (SEGMENT_OVERLAP_SAMPLES * 1000) / SAMPLE_RATE
            hasOverlapRolled = true
            pendingFinalPreRoll = FloatArray(0)
            lastPartialSubmitMs = System.currentTimeMillis()
        }

        fun drainCompletedSegments() {
            while (true) {
                val segSamples: FloatArray = synchronized(vadLock) {
                    val activeVad = vad ?: return@synchronized null
                    if (activeVad.empty()) {
                        null
                    } else {
                        val s = activeVad.front().samples
                        activeVad.pop()
                        s
                    }
                } ?: break

                val speechStillActive = synchronized(vadLock) {
                    vad?.isSpeechDetected() == true
                }

                val finalEpoch = utteranceEpoch.incrementAndGet()
                val curSession = sessionEpoch.get()

                if (hasOverlapRolled) {
                    // Already emitted overlapping segments for the prefix; emit only the remaining overlapped tail
                    val tailSamples = inSpeechAcc.toFloatArray()
                    if (tailSamples.size >= MIN_FINAL_SAMPLES && hasSpeechEnergy(tailSamples)) {
                        val startMs = (speechSegStartSample * 1000L) / SAMPLE_RATE
                        val endMs = startMs + (tailSamples.size * 1000L) / SAMPLE_RATE
                        val paddedSeg = padUtteranceForAsr(tailSamples, FloatArray(0), tailSamples = 3200)
                        enqueueFinalDecodeTask(
                            DecodeTask(
                                samples = paddedSeg,
                                epoch = finalEpoch,
                                sessionId = curSession,
                                isFinal = true,
                                startMs = startMs,
                                endMs = endMs,
                                overlapMs = currentOverlapMs,
                                preRollMs = 0
                            )
                        )
                    }
                    hasOverlapRolled = false
                    currentOverlapMs = 0
                    pendingFinalPreRoll = FloatArray(0)
                } else if (segSamples.size >= MIN_FINAL_SAMPLES && hasSpeechEnergy(segSamples)) {
                    val preLen = minOf(3200, pendingFinalPreRoll.size)
                    val preRollMs = (preLen * 1000) / SAMPLE_RATE
                    val startMs = (speechSegStartSample * 1000L) / SAMPLE_RATE
                    val endMs = startMs + (segSamples.size * 1000L) / SAMPLE_RATE
                    val paddedSeg = padUtteranceForAsr(segSamples, pendingFinalPreRoll)
                    pendingFinalPreRoll = FloatArray(0)
                    enqueueFinalDecodeTask(
                        DecodeTask(
                            samples = paddedSeg,
                            epoch = finalEpoch,
                            sessionId = curSession,
                            isFinal = true,
                            startMs = startMs,
                            endMs = endMs,
                            overlapMs = 0,
                            preRollMs = preRollMs
                        )
                    )
                } else {
                    pendingFinalPreRoll = FloatArray(0)
                }
                wasSpeechDetected = speechStillActive
                inSpeechAcc.clear()
            }
        }

        while (isWorkerRunning) {
            val chunk = try {
                pcmQueue.poll(100, TimeUnit.MILLISECONDS)
            } catch (_: InterruptedException) {
                break
            }
            if (chunk?.isStopPill == true) break

            if (resetPipelineRequested) {
                resetPipelineRequested = false
                vadPending.clear()
                preRollRing.clear()
                inSpeechAcc.clear()
                pendingFinalPreRoll = FloatArray(0)
                wasSpeechDetected = false
                hasOverlapRolled = false
                currentOverlapMs = 0
                lastPartialSubmitMs = 0L
                vadPendingStartSample = 0L
                speechSegStartSample = 0L
                decodeQueue.clear()
                utteranceEpoch.incrementAndGet()
                synchronized(vadLock) {
                    vad?.reset()
                }
            }

            val hasVad = synchronized(vadLock) { vad != null }
            if (!hasVad) {
                if (chunk != null && chunk.samples.isNotEmpty()) {
                    if (vadPending.size == 0 && chunk.startSample >= 0L) {
                        vadPendingStartSample = chunk.startSample
                    }
                    vadPending.append(chunk.samples)
                    if (vadPending.size > SAMPLE_RATE * 4) {
                        val drop = vadPending.size - SAMPLE_RATE * 4
                        vadPending.consumePrefix(drop)
                        vadPendingStartSample += drop.toLong()
                    }
                }
                if (flushRequested) {
                    flushRequested = false
                    vadPending.clear()
                    inSpeechAcc.clear()
                    preRollRing.clear()
                    pendingFinalPreRoll = FloatArray(0)
                    wasSpeechDetected = false
                    hasOverlapRolled = false
                    currentOverlapMs = 0
                }
                continue
            }

            if (chunk != null && chunk.samples.isNotEmpty()) {
                if (vadPending.size == 0 && chunk.startSample >= 0L) {
                    vadPendingStartSample = chunk.startSample
                }
                vadPending.append(chunk.samples)
            }

            var consumed = 0
            while (consumed + VAD_WINDOW_SIZE <= vadPending.size) {
                val frameStartSample = vadPendingStartSample + consumed.toLong()
                val frameEndSample = frameStartSample + VAD_WINDOW_SIZE.toLong()
                val window = vadPending.slice(consumed, VAD_WINDOW_SIZE)
                consumed += VAD_WINDOW_SIZE

                var speechNow = false
                synchronized(vadLock) {
                    val activeVad = vad ?: return@synchronized
                    activeVad.acceptWaveform(window)
                    speechNow = activeVad.isSpeechDetected()
                }

                if (!wasSpeechDetected && speechNow) {
                    wasSpeechDetected = true
                    hasOverlapRolled = false
                    currentOverlapMs = 0
                    utteranceEpoch.incrementAndGet()
                    inSpeechAcc.clear()
                    val preArr = if (preRollRing.size > 0) preRollRing.toFloatArray() else FloatArray(0)
                    pendingFinalPreRoll = preArr
                    speechSegStartSample = (frameStartSample - preArr.size).coerceAtLeast(0L)
                    if (preArr.isNotEmpty()) {
                        inSpeechAcc.append(preArr)
                    }
                    lastPartialSubmitMs = System.currentTimeMillis()
                }

                if (speechNow) {
                    if (inSpeechAcc.size + window.size <= SAMPLE_RATE * 10) {
                        inSpeechAcc.append(window)
                    }
                    // Stage 4: Slice small overlapping windows (3.0s with 0.5s overlap) on continuous speech
                    submitOverlappingWindowIfReady(frameEndSample)
                } else {
                    preRollRing.appendCapped(window, VAD_PRE_ROLL_SAMPLES)
                }

                drainCompletedSegments()
            }
            if (consumed > 0) {
                vadPending.consumePrefix(consumed)
                vadPendingStartSample += consumed.toLong()
            }

            if (flushRequested) {
                flushRequested = false
                synchronized(vadLock) {
                    var fConsumed = 0
                    while (fConsumed + VAD_WINDOW_SIZE <= vadPending.size) {
                        vad?.acceptWaveform(vadPending.slice(fConsumed, VAD_WINDOW_SIZE))
                        fConsumed += VAD_WINDOW_SIZE
                    }
                    if (fConsumed > 0) {
                        vadPending.consumePrefix(fConsumed)
                        vadPendingStartSample += fConsumed.toLong()
                    }
                    vad?.flush()
                }
                drainCompletedSegments()
                synchronized(vadLock) {
                    vad?.reset()
                }
                inSpeechAcc.clear()
                preRollRing.clear()
                pendingFinalPreRoll = FloatArray(0)
                wasSpeechDetected = false
                hasOverlapRolled = false
                currentOverlapMs = 0
                continue
            }

            val now = System.currentTimeMillis()
            val adaptiveIntervalMs = maxOf(PARTIAL_DECODE_INTERVAL_MS, lastDecodeDurationMs + 250L)
            if (wasSpeechDetected &&
                !isDecodingNow &&
                decodeQueue.isEmpty() &&
                inSpeechAcc.size >= MIN_PARTIAL_SAMPLES &&
                (now - lastPartialSubmitMs) >= adaptiveIntervalMs
            ) {
                lastPartialSubmitMs = now
                val rawSnapshot = inSpeechAcc.toFloatArray()
                if (hasSpeechEnergy(rawSnapshot)) {
                    val startMs = (speechSegStartSample * 1000L) / SAMPLE_RATE
                    val endMs = startMs + (rawSnapshot.size * 1000L) / SAMPLE_RATE
                    val snapshot = padUtteranceForAsr(rawSnapshot, FloatArray(0), tailSamples = 2400)
                    decodeQueue.offer(
                        DecodeTask(
                            samples = snapshot,
                            epoch = utteranceEpoch.get(),
                            sessionId = sessionEpoch.get(),
                            isFinal = false,
                            startMs = startMs,
                            endMs = endMs,
                            overlapMs = currentOverlapMs,
                            preRollMs = 0
                        )
                    )
                }
            }
        }
        Log.d(TAG, "Sherpa-ONNX VAD worker exited")
    }

    private fun detectSpokenLanguageWithSli(samples: FloatArray): String {
        if (samples.size < MIN_SLI_SAMPLES) return ""
        return synchronized(sliLock) {
            val sli = spokenLanguageId ?: return@synchronized ""
            try {
                val stream = sli.createStream()
                stream.acceptWaveform(samples, SAMPLE_RATE)
                val raw = sli.compute(stream)
                stream.release()
                raw.lowercase()
                    .replace("<|", "")
                    .replace("|>", "")
                    .replace("<", "")
                    .replace(">", "")
                    .split("-")[0]
                    .trim()
            } catch (t: Throwable) {
                Log.w(TAG, "SLI error: ${t.message}")
                ""
            }
        }
    }

    private fun isSliCompatible(sliLang: String, selectedLang: String): Boolean {
        val norm = selectedLang.lowercase()
        if (norm == "auto" || sliLang.isEmpty()) return true
        return when (norm) {
            "en" -> sliLang == "en"
            "ja" -> sliLang == "ja"
            "ko" -> sliLang == "ko"
            "ta", "hi", "te", "kn" -> sliLang in setOf(
                "ta", "hi", "te", "kn", "ml", "mr", "bn", "gu", "pa", "ur", "ne", "si"
            )
            else -> true
        }
    }

    private fun runDecodeWorkerLoop() {
        Log.d(TAG, "Sherpa-ONNX Decode worker started")
        while (isWorkerRunning) {
            val task = try {
                decodeQueue.take()
            } catch (_: InterruptedException) {
                break
            }
            if (task.stopPill || !isWorkerRunning) break
            if (task.samples.isEmpty()) continue

            if (!isListeningSessionRequested || activeMode != "playback" || task.sessionId != sessionEpoch.get()) {
                continue
            }

            if (!task.isFinal && (task.epoch < utteranceEpoch.get() || decodeQueue.any { it.isFinal })) {
                continue
            }

            val selectedLang = activeLanguage
            isDecodingNow = true
            val decodeStartMs = System.currentTimeMillis()
            var sliDetectedLang = ""
            val decoded = try {
                // Apply safe GTCRN neural speech denoising + RMS gain normalization for crisp ASR
                val denoisedSamples = denoiseSpeechSegment(task.samples)
                val cleanSamples = normalizeSamplesForAsr(denoisedSamples)
                val isWhisperOrSvLoaded =
                    loadedModelId.contains("whisper") || loadedModelId == MODEL_SENSE_VOICE_MULTI
                // If Spoken Language Identification (Whisper Tiny) is installed, gate non-selected languages acoustically first
                if (selectedLang != "auto" && !isWhisperOrSvLoaded) {
                    sliDetectedLang = detectSpokenLanguageWithSli(cleanSamples)
                    if (sliDetectedLang.isNotEmpty() && !isSliCompatible(sliDetectedLang, selectedLang)) {
                        Log.d(TAG, "SLI rejected segment: selected=$selectedLang, acoustic=$sliDetectedLang")
                        DecodedSpeechResult("", sliDetectedLang, task.startMs, task.endMs, emptyList())
                    } else {
                        synchronized(recLock) {
                            val rec = offlineRecognizer
                                ?: return@synchronized DecodedSpeechResult("", "", task.startMs, task.endMs, emptyList())
                            if (!isLoadedModelCompatibleWithSelectedLanguage(selectedLang)) {
                                return@synchronized DecodedSpeechResult("", "", task.startMs, task.endMs, emptyList())
                            }
                            decodeFloatSamples(rec, cleanSamples, task)
                        }
                    }
                } else {
                    if (selectedLang == "auto" && !isWhisperOrSvLoaded) {
                        sliDetectedLang = detectSpokenLanguageWithSli(cleanSamples)
                    }
                    synchronized(recLock) {
                        val rec = offlineRecognizer
                            ?: return@synchronized DecodedSpeechResult("", "", task.startMs, task.endMs, emptyList())
                        if (!isLoadedModelCompatibleWithSelectedLanguage(selectedLang)) {
                            return@synchronized DecodedSpeechResult("", "", task.startMs, task.endMs, emptyList())
                        }
                        decodeFloatSamples(rec, cleanSamples, task)
                    }
                }
            } finally {
                lastDecodeDurationMs = (System.currentTimeMillis() - decodeStartMs).coerceAtLeast(10L)
                isDecodingNow = false
            }

            if (!isListeningSessionRequested || activeMode != "playback" || task.sessionId != sessionEpoch.get()) {
                continue
            }

            val cleanText = decoded.text
            val detectedLang = decoded.detectedLang
            if (cleanText.isEmpty() || !cleanText.any { it.isLetterOrDigit() }) {
                continue
            }

            val effectiveDetected = if (detectedLang.isNotBlank()) detectedLang else sliDetectedLang
            if (!matchesSelectedLanguage(cleanText, effectiveDetected, selectedLang)) {
                Log.d(TAG, "Filtered non-selected language output (selected=$selectedLang, detected=$effectiveDetected): $cleanText")
                continue
            }

            if (!task.isFinal) {
                if (task.epoch < utteranceEpoch.get() || decodeQueue.any { it.isFinal }) {
                    continue
                }
                if (cleanText.length >= 2 && cleanText != lastPartialText) {
                    lastPartialText = cleanText
                    val outLang = resolveEmittedLanguage(effectiveDetected, selectedLang)
                    val emitSession = task.sessionId
                    val seq = captionSequence.incrementAndGet()
                    mainHandler.post {
                        if (!isListeningSessionRequested || activeMode != "playback" || emitSession != sessionEpoch.get()) {
                            return@post
                        }
                        channel.invokeMethod("onTranscription", mapOf(
                            "text" to cleanText,
                            "isFinal" to false,
                            "language" to outLang,
                            "startMs" to decoded.startMs,
                            "endMs" to decoded.endMs,
                            "overlapMs" to task.overlapMs,
                            "sequence" to seq,
                            "segments" to decoded.segments
                        ))
                    }
                }
            } else {
                lastPartialText = ""
                lastFinalText = cleanText
                val outLang = resolveEmittedLanguage(effectiveDetected, selectedLang)
                val emitSession = task.sessionId
                val seq = captionSequence.incrementAndGet()
                Log.d(TAG, "Sherpa-ONNX Confirmed Final ($loadedModelId/$outLang [${decoded.startMs}-${decoded.endMs}ms]): $cleanText")
                mainHandler.post {
                    if (!isListeningSessionRequested || activeMode != "playback" || emitSession != sessionEpoch.get()) {
                        return@post
                    }
                    channel.invokeMethod("onTranscription", mapOf(
                        "text" to cleanText,
                        "isFinal" to true,
                        "language" to outLang,
                        "startMs" to decoded.startMs,
                        "endMs" to decoded.endMs,
                        "overlapMs" to task.overlapMs,
                        "sequence" to seq,
                        "segments" to decoded.segments
                    ))
                }
            }
        }
        Log.d(TAG, "Sherpa-ONNX Decode worker exited")
    }

    private fun isLoadedModelCompatibleWithSelectedLanguage(langCode: String): Boolean {
        val norm = langCode.lowercase()
        if (norm == "auto") return true
        return when (norm) {
            "en" -> loadedModelId == MODEL_PARAKEET_110M_EN ||
                loadedModelId == MODEL_PARAKEET_06B_EN ||
                loadedModelId == MODEL_PARAKEET_06B_V3 ||
                loadedModelId == MODEL_SENSE_VOICE_MULTI ||
                loadedModelId == MODEL_MOONSHINE_TINY_EN ||
                loadedModelId == MODEL_MOONSHINE_BASE_EN ||
                loadedModelId == MODEL_WHISPER_SMALL_MULTI ||
                loadedModelId == MODEL_WHISPER_BASE_MULTI ||
                loadedModelId == MODEL_WHISPER_TINY_MULTI
            "ja" -> loadedModelId == MODEL_MOONSHINE_BASE_JA ||
                loadedModelId == MODEL_MOONSHINE_TINY_JA ||
                loadedModelId == MODEL_SENSE_VOICE_MULTI ||
                loadedModelId == MODEL_OMNILINGUAL_300M ||
                loadedModelId == MODEL_WHISPER_SMALL_MULTI ||
                loadedModelId == MODEL_WHISPER_BASE_MULTI ||
                loadedModelId == MODEL_WHISPER_TINY_MULTI ||
                loadedModelId == MODEL_DOLPHIN_MULTI
            "ko" -> loadedModelId == MODEL_SENSE_VOICE_MULTI ||
                loadedModelId == MODEL_MOONSHINE_TINY_KO ||
                loadedModelId == MODEL_OMNILINGUAL_300M ||
                loadedModelId == MODEL_WHISPER_SMALL_MULTI ||
                loadedModelId == MODEL_WHISPER_BASE_MULTI ||
                loadedModelId == MODEL_WHISPER_TINY_MULTI ||
                loadedModelId == MODEL_DOLPHIN_MULTI
            "ta", "hi", "te" -> loadedModelId == MODEL_OMNILINGUAL_300M ||
                loadedModelId == MODEL_DOLPHIN_MULTI ||
                loadedModelId == MODEL_WHISPER_SMALL_MULTI ||
                loadedModelId == MODEL_WHISPER_BASE_MULTI ||
                loadedModelId == MODEL_WHISPER_TINY_MULTI
            "kn" -> loadedModelId == MODEL_OMNILINGUAL_300M ||
                loadedModelId == MODEL_WHISPER_SMALL_MULTI ||
                loadedModelId == MODEL_WHISPER_BASE_MULTI ||
                loadedModelId == MODEL_WHISPER_TINY_MULTI
            else -> true
        }
    }

    private fun isKnownEnglishToken(rawWord: String): Boolean {
        val w = rawWord.lowercase().trim('\'', '"', '.', ',', '!', '?', ':', ';', '-', '(', ')')
        if (w.isEmpty()) return false
        if (w.all { it.isDigit() }) return true
        if (ENGLISH_CORE_WORDS.contains(w)) return true
        // Contractions like don't, I'm, it's, we're, you've, they'll, wouldn't
        val baseContraction = w.substringBefore('\'')
        if (w.contains('\'') && baseContraction.length >= 1 &&
            (ENGLISH_CORE_WORDS.contains(baseContraction) ||
                baseContraction in setOf("don", "can", "won", "didn", "doesn", "isn", "aren", "wasn", "weren", "haven", "hasn", "hadn", "couldn", "wouldn", "shouldn", "let", "that", "there", "here", "what", "who"))
        ) {
            return true
        }
        // Common English derivational / inflectional suffixes on >=4-letter words
        if (w.length >= 4) {
            val englishSuffixes = listOf(
                "ing", "tion", "sion", "ment", "ness", "able", "ible", "ious",
                "eous", "ful", "less", "est", "ed", "ly", "er", "ers", "ies", "es", "s"
            )
            for (suf in englishSuffixes) {
                if (w.endsWith(suf)) {
                    val stem = w.removeSuffix(suf)
                    if (stem.length >= 3 && ENGLISH_CORE_WORDS.contains(stem)) return true
                    if (suf == "tion" || suf == "sion" || suf == "ment" || suf == "ness" || suf == "able") {
                        return true
                    }
                }
            }
        }
        return false
    }

    private fun isPlausibleEnglishSpeech(text: String): Boolean {
        val words = text.trim().split(Regex("\\s+")).filter { it.isNotEmpty() }
        if (words.isEmpty()) return false

        val normalizedWords = words.map {
            it.lowercase().replace(Regex("[^a-z0-9']"), "")
        }.filter { it.isNotEmpty() }
        if (normalizedWords.isEmpty()) return false

        // Reject pure hesitation / filler hallucinations ("uh", "um", "ah", "mm", "hmm", etc.)
        if (normalizedWords.all { ENGLISH_HESITATION_ONLY.contains(it) }) {
            return false
        }

        // Reject stopword / random syllable soup with zero real content words (e.g. "a the in of", "la na ka")
        if (normalizedWords.all { ENGLISH_STOP_SOUP.contains(it) }) {
            return false
        }

        // Excessive single-char words in phrase (e.g. "a i o k")
        val singleCharWords = normalizedWords.count { it.length == 1 && it[0].isLetter() }
        if (singleCharWords >= 3 && singleCharWords.toDouble() / normalizedWords.size > 0.40) {
            return false
        }

        // Heavily repeated consecutive words (e.g. "the the the", "na na na")
        if (normalizedWords.size >= 3) {
            var repeats = 0
            for (i in 1 until normalizedWords.size) {
                if (normalizedWords[i] == normalizedWords[i - 1]) repeats++
            }
            if (repeats.toDouble() / (normalizedWords.size - 1) > 0.50) {
                return false
            }
        }

        // Single-word check: block single isolated letter unless numeric
        if (normalizedWords.size == 1) {
            val w = normalizedWords[0]
            if (w.length == 1 && !w[0].isDigit()) return false
            if (w.length == 2 && !isKnownEnglishToken(w) && !w.all { it.isDigit() }) {
                return false
            }
            return true
        }

        // Reject unpronounceable consonant-cluster gibberish while keeping technical/domain nouns
        val pronounceableCount = normalizedWords.count { w ->
            w.any { ch -> ch in "aeiouy0123456789" } || isKnownEnglishToken(w)
        }
        val pronounceableRatio = pronounceableCount.toDouble() / normalizedWords.size
        if (normalizedWords.size >= 3 && pronounceableRatio < 0.65) {
            return false
        }

        return true
    }

    private fun matchesSelectedLanguage(text: String, detectedLang: String, selectedLang: String): Boolean {
        val norm = selectedLang.lowercase()
        if (norm == "auto") return true

        var latinCount = 0
        var taCount = 0
        var hiCount = 0
        var teCount = 0
        var knCount = 0
        var jaKanaCount = 0
        var cjkCount = 0
        var koSyllableCount = 0
        var koJamoCount = 0
        var otherLetterCount = 0

        for (ch in text) {
            val code = ch.code
            when {
                ch.isDigit() -> {}
                code in 0x0041..0x005A || code in 0x0061..0x007A -> latinCount++
                code in 0x0B80..0x0BFF -> taCount++
                code in 0x0900..0x097F -> hiCount++
                code in 0x0C00..0x0C7F -> teCount++
                code in 0x0C80..0x0CFF -> knCount++
                code in 0x3040..0x30FF -> jaKanaCount++
                code in 0x4E00..0x9FFF -> cjkCount++
                code in 0xAC00..0xD7AF -> koSyllableCount++
                code in 0x1100..0x11FF || code in 0x3130..0x318F -> koJamoCount++
                ch.isLetter() -> otherLetterCount++
            }
        }

        val koCount = koSyllableCount + koJamoCount
        val totalLetters = latinCount + taCount + hiCount + teCount + knCount + jaKanaCount + cjkCount + koCount + otherLetterCount
        if (totalLetters == 0) return false

        val scriptMatches = when (norm) {
            "en" -> latinCount > 0 && (taCount + hiCount + teCount + knCount + jaKanaCount + cjkCount + koCount + otherLetterCount) == 0
            "ta" -> taCount > 0 && taCount * 3 >= totalLetters * 2 && totalLetters >= 2
            "hi" -> hiCount > 0 && hiCount * 3 >= totalLetters * 2 && totalLetters >= 2
            "te" -> teCount > 0 && teCount * 3 >= totalLetters * 2 && totalLetters >= 2
            "kn" -> knCount > 0 && knCount * 3 >= totalLetters * 2 && totalLetters >= 2
            "ja" -> {
                val validTotal = (jaKanaCount + cjkCount) > 0 &&
                    koCount == 0 &&
                    (taCount + hiCount + teCount + knCount) == 0 &&
                    (jaKanaCount + cjkCount) * 3 >= totalLetters * 2
                // Require at least one Hiragana/Katakana for 3+ letter utterances so pure Chinese Hanzi does not pass as Japanese
                validTotal && (jaKanaCount > 0 || totalLetters <= 2)
            }
            "ko" -> koSyllableCount > 0 && jaKanaCount == 0 && (taCount + hiCount + teCount + knCount) == 0 && koCount * 3 >= totalLetters * 2
            else -> true
        }
        if (!scriptMatches) return false

        // Reject if an ASR model or acoustic identifier explicitly tagged a different language
        val cleanDetected = detectedLang.lowercase().trim()
        if (cleanDetected.isNotEmpty() && cleanDetected != "auto" && cleanDetected != norm) {
            val isIndicSameFamily = norm in setOf("ta", "hi", "te", "kn") &&
                cleanDetected in setOf("ta", "hi", "te", "kn")
            // Script check already isolates ta/hi/te/kn cleanly, so reject any mismatch outside same-family confusion
            if (!isIndicSameFamily) {
                return false
            }
        }

        // Enforce English plausibility gate to reject non-English phonetic hallucinations from Parakeet/Moonshine EN
        if (norm == "en" && latinCount > 0) {
            if (!isPlausibleEnglishSpeech(text)) {
                return false
            }
        }

        return true
    }

    private fun decodeFloatSamples(
        rec: OfflineRecognizer,
        samples: FloatArray,
        task: DecodeTask
    ): DecodedSpeechResult {
        return try {
            val stream = rec.createStream()
            stream.acceptWaveform(samples, SAMPLE_RATE)
            rec.decode(stream)
            val result = rec.getResult(stream)
            val raw = result.text
            val langTag = result.lang
            val rawTimestamps = result.timestamps
            val rawDurations = result.durations
            stream.release()

            val tagMatch = Regex("<\\|?([a-z]{2})(?:[-_][A-Za-z]{2})?\\|?>").find(raw)
            val detectedLang = when {
                langTag.isNotBlank() -> langTag.replace("<|", "").replace("|>", "").replace("<", "").replace(">", "").split("-", "_")[0].lowercase().trim()
                tagMatch != null -> tagMatch.groupValues[1].lowercase().trim()
                else -> ""
            }

            val cleaned = raw
                .replace(Regex("<[^>]+>"), " ")
                .replace(Regex("\\[[^\\]]*(?:BLANK_AUDIO|MUSIC|APPLAUSE|SILENCE|NOISE|INAUDIBLE|LAUGHTER|FOREIGN|SIGH|CHEERING)[^\\]]*\\]", RegexOption.IGNORE_CASE), " ")
                .replace(Regex("\\([^)]*(?:music|applause|silence|laughter|noise|inaudible|foreign|sigh|cheering)[^)]*\\)", RegexOption.IGNORE_CASE), " ")
                .replace("♪", " ")
                .replace("♫", " ")
                .replace("▁", " ")
                .replace(Regex("\\s+"), " ")
                .trim()

            if (cleaned.isEmpty() || (cleaned.length == 1 && !cleaned[0].isLetterOrDigit())) {
                DecodedSpeechResult("", detectedLang, task.startMs, task.endMs, emptyList())
            } else {
                val refinedStartMs = if (rawTimestamps.isNotEmpty()) {
                    val relStart = rawTimestamps.first().toDouble().coerceAtLeast(0.0)
                    task.startMs + (relStart * 1000.0).toLong()
                } else {
                    task.startMs
                }
                val refinedEndMs = if (rawTimestamps.isNotEmpty()) {
                    val lastDur = if (rawDurations.isNotEmpty()) rawDurations.last().toDouble().coerceAtLeast(0.15) else 0.25
                    val relEnd = (rawTimestamps.last().toDouble() + lastDur).coerceAtLeast(0.15)
                    maxOf(refinedStartMs + 150L, task.startMs + (relEnd * 1000.0).toLong())
                } else {
                    maxOf(refinedStartMs + 150L, task.endMs)
                }
                val segments = listOf(
                    mapOf<String, Any>(
                        "text" to cleaned,
                        "startMs" to refinedStartMs,
                        "endMs" to refinedEndMs
                    )
                )
                DecodedSpeechResult(cleaned, detectedLang, refinedStartMs, refinedEndMs, segments)
            }
        } catch (t: Throwable) {
            Log.w(TAG, "Sherpa-ONNX decode error", t)
            DecodedSpeechResult("", "", task.startMs, task.endMs, emptyList())
        }
    }

    private fun resolveEmittedLanguage(detectedLang: String, selectedLang: String): String {
        if (selectedLang != "auto" && selectedLang.isNotBlank()) {
            return selectedLang
        }
        if (loadedModelId == MODEL_PARAKEET_110M_EN ||
            loadedModelId == MODEL_PARAKEET_06B_EN ||
            loadedModelId == MODEL_MOONSHINE_TINY_EN ||
            loadedModelId == MODEL_MOONSHINE_BASE_EN
        ) {
            return "en"
        }
        if (loadedModelId == MODEL_MOONSHINE_TINY_JA || loadedModelId == MODEL_MOONSHINE_BASE_JA) {
            return "ja"
        }
        if (loadedModelId == MODEL_MOONSHINE_TINY_KO) return "ko"
        if (detectedLang.isNotBlank()) return detectedLang
        return "en"
    }

    fun cleanup() {
        isListeningSessionRequested = false
        isRecognizing = false
        sessionEpoch.incrementAndGet()
        mainHandler.removeCallbacksAndMessages(null)
        stopAsrWorker()

        try {
            speechRecognizer?.stopListening()
            speechRecognizer?.cancel()
            speechRecognizer?.destroy()
        } catch (e: Exception) {
            // ignore
        }
        speechRecognizer = null

        synchronized(recLock) {
            try {
                offlineRecognizer?.release()
            } catch (_: Exception) {}
            offlineRecognizer = null
        }
        synchronized(sliLock) {
            try {
                spokenLanguageId?.release()
            } catch (_: Exception) {}
            spokenLanguageId = null
        }
        synchronized(vadLock) {
            try {
                vad?.release()
            } catch (_: Exception) {}
            vad = null
        }
        synchronized(denoiserLock) {
            try {
                offlineDenoiser?.release()
            } catch (_: Exception) {}
            offlineDenoiser = null
        }
    }
}
