import 'dart:async';
import 'package:flutter/material.dart' show ThemeMode, debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:uuid/uuid.dart';
import '../models/enums.dart';
import '../models/caption_entry.dart';
import '../models/caption_session.dart';
import '../models/subtitle_style.dart';
import '../core/constants/language_constants.dart';
import '../services/audio_capture_service.dart';
import '../services/overlay_service.dart';
import '../services/database_service.dart';
import '../services/speech_recognition_service.dart';
import '../services/subtitle_synchronizer.dart';
import '../services/translation_service.dart';
import '../services/tts_service.dart';
import '../core/providers/app_providers.dart';

/// Central session manager that coordinates audio capture, recognition, 
/// translation, and subtitle display
class SessionManager {
  final Ref ref;
  final AudioCaptureService _audioCaptureService = AudioCaptureService();
  final OverlayService _overlayService = OverlayService();
  final DatabaseService _databaseService = DatabaseService();
  final SpeechRecognitionService _speechService = SpeechRecognitionService.shared;
  final SubtitleSynchronizer _subtitleSynchronizer = SubtitleSynchronizer();
  final TranslationService _translationService = TranslationService();
  final TtsService _ttsService = TtsService.shared;
  final _uuid = const Uuid();

  CaptionSession? _currentSession;
  StreamSubscription<List<int>>? _audioSubscription;
  StreamSubscription<TranscriptionResult>? _transcriptionSubscription;
  StreamSubscription<Map<String, dynamic>>? _modelStatusSubscription;
  StreamSubscription<String>? _statusSubscription;
  StreamSubscription<void>? _closeSubscription;
  StreamSubscription<String>? _modeChangedSubscription;
  StreamSubscription<bool>? _themeModeChangedSubscription;
  ProviderSubscription<SupportedLanguage>? _sourceLangSub;
  ProviderSubscription<SupportedLanguage>? _targetLangSub;
  ProviderSubscription<CaptionMode>? _captionModeSub;
  ProviderSubscription<SubtitleStyle>? _styleSub;
  ProviderSubscription<ProcessingMode>? _processingModeSub;
  ProviderSubscription<bool>? _ttsEnabledSub;
  ProviderSubscription<ThemeMode>? _themeModeSub;
  Timer? _durationTimer;
  Timer? _partialDebounceTimer;
  bool _isTranslating = false;
  bool _isStopping = false;
  int _lastPartialTransTimeMs = 0;

  CaptionSession? get currentSession => _currentSession;
  OverlayService get overlayService => _overlayService;

  SessionManager(this.ref) {
    _statusSubscription = _audioCaptureService.statusStream.listen(_onStatusChange);
    _modeChangedSubscription = _overlayService.onModeChanged.listen(_onOverlayModeChanged);
    _themeModeChangedSubscription = _overlayService.onThemeModeChanged.listen(_onOverlayThemeModeChanged);
    _sourceLangSub = ref.listen<SupportedLanguage>(
      sourceLanguageProvider,
      _onSourceLanguageChanged,
    );
    _targetLangSub = ref.listen<SupportedLanguage>(
      targetLanguageProvider,
      _onTargetLanguageChanged,
    );
    _captionModeSub = ref.listen<CaptionMode>(
      captionModeProvider,
      _onCaptionModeChanged,
    );
    _translationService.setProcessingMode(ref.read(processingModeProvider));
    _styleSub = ref.listen<SubtitleStyle>(
      subtitleStyleProvider,
      _onSubtitleStyleChanged,
    );
    _processingModeSub = ref.listen<ProcessingMode>(
      processingModeProvider,
      _onProcessingModeChanged,
    );
    _ttsEnabledSub = ref.listen<bool>(
      ttsEnabledProvider,
      (prev, next) {
        if (!next) {
          unawaited(_ttsService.stop());
        }
      },
    );
    _themeModeSub = ref.listen<ThemeMode>(
      themeModeProvider,
      (prev, next) {
        if (_overlayService.isVisible) {
          unawaited(_overlayService.setThemeMode(next == ThemeMode.dark));
        }
      },
    );
  }

  void _onOverlayThemeModeChanged(bool isDark) {
    final currentPalette = ref.read(visualPaletteProvider);
    final nextMode = isDark ? ThemeMode.dark : ThemeMode.light;
    final nextPalette =
        !isDark ? 'light' : (currentPalette == 'light' ? 'oled' : currentPalette);
    if (ref.read(themeModeProvider) != nextMode) {
      ref.read(themeModeProvider.notifier).state = nextMode;
    }
    if (ref.read(visualPaletteProvider) != nextPalette) {
      ref.read(visualPaletteProvider.notifier).state = nextPalette;
    }
    unawaited(AppPreferences.saveTheme(nextMode, nextPalette));
  }

  bool _isWaitingPrompt(String text) {
    return text.isEmpty ||
        text.startsWith('Capturing') ||
        text.startsWith('Listening') ||
        text.startsWith('Downloading') ||
        text.startsWith('AI Model') ||
        text.startsWith('Switching') ||
        text.startsWith('Speech Model') ||
        text.startsWith('Play any') ||
        text.startsWith('Live Subtitles') ||
        text.startsWith('Could not download') ||
        text == '...';
  }

  void _onOverlayModeChanged(String modeName) {
    final targetMode = CaptionMode.values.firstWhere(
      (m) => m.name == modeName,
      orElse: () => CaptionMode.both,
    );
    if (ref.read(captionModeProvider) != targetMode) {
      ref.read(captionModeProvider.notifier).state = targetMode;
    }
  }

  void _onSourceLanguageChanged(SupportedLanguage? prev, SupportedLanguage next) {
    if (_currentSession == null || _isStopping) return;
    if (prev?.code == next.code) return;

    _partialDebounceTimer?.cancel();
    _isTranslating = false;
    _subtitleSynchronizer.reset();
    _speechService.setSourceLanguage(next.code);

    final audioSource = ref.read(audioSourceProvider);
    final promptOrig = audioSource == AudioSource.systemAudio
        ? 'Capturing Audio (${next.name})...'
        : 'Listening for ${next.name} speech...';
    final promptTrans = audioSource == AudioSource.systemAudio
        ? 'Play ${next.name} audio to caption & translate'
        : 'Speak in ${next.name}';

    ref.read(currentOriginalTextProvider.notifier).state = promptOrig;
    ref.read(currentTranslatedTextProvider.notifier).state = promptTrans;

    if (_overlayService.isVisible) {
      unawaited(_overlayService.updateSubtitleText(
        originalText: promptOrig,
        translatedText: promptTrans,
        displayMode: ref.read(captionModeProvider).name,
      ));
    }
  }

  void _onTargetLanguageChanged(SupportedLanguage? prev, SupportedLanguage next) {
    if (_currentSession == null || _isStopping) return;
    if (prev?.code == next.code) return;

    final currentOrig = ref.read(currentOriginalTextProvider);
    if (_isWaitingPrompt(currentOrig)) return;

    final sourceLang = ref.read(sourceLanguageProvider);
    final effectiveSource = sourceLang.code == 'auto'
        ? detectLanguageFromScript(currentOrig, 'en')
        : sourceLang.code;

    final activeMode = ref.read(processingModeProvider);
    unawaited(() async {
      final translated = effectiveSource == next.code
          ? currentOrig
          : await _translationService.translateText(
              text: currentOrig,
              sourceLanguage: effectiveSource,
              targetLanguage: next.code,
              isFinal: true,
              mode: activeMode,
            );
      if (_currentSession == null || _isStopping) return;
      if (ref.read(targetLanguageProvider).code != next.code) return;
      final outText = translated.isNotEmpty ? translated : currentOrig;
      ref.read(currentTranslatedTextProvider.notifier).state = outText;
      if (_overlayService.isVisible) {
        await _overlayService.updateSubtitleText(
          originalText: currentOrig,
          translatedText: outText,
          displayMode: ref.read(captionModeProvider).name,
        );
      }
    }());
  }

  void _onCaptionModeChanged(CaptionMode? prev, CaptionMode next) {
    if (_currentSession == null || _isStopping || !_overlayService.isVisible) return;
    if (prev == next) return;
    unawaited(_overlayService.updateSubtitleText(
      originalText: ref.read(currentOriginalTextProvider),
      translatedText: ref.read(currentTranslatedTextProvider),
      displayMode: next.name,
    ));
  }

  void _onSubtitleStyleChanged(SubtitleStyle? prev, SubtitleStyle next) {
    if (_currentSession == null || _isStopping || !_overlayService.isVisible) return;
    unawaited(_overlayService.updateStyle(next));
  }

  void _onProcessingModeChanged(ProcessingMode? prev, ProcessingMode next) {
    _translationService.setProcessingMode(next);
    unawaited(_speechService.setProcessingMode(next.name));

    if (_currentSession == null || _isStopping || prev == next) return;
    final currentOrig = ref.read(currentOriginalTextProvider);
    if (_isWaitingPrompt(currentOrig)) return;

    final sourceLang = ref.read(sourceLanguageProvider);
    final targetLang = ref.read(targetLanguageProvider);
    final effectiveSource = sourceLang.code == 'auto'
        ? detectLanguageFromScript(currentOrig, 'en')
        : sourceLang.code;

    if (effectiveSource == targetLang.code) return;

    unawaited(() async {
      final translated = await _translationService.translateText(
        text: currentOrig,
        sourceLanguage: effectiveSource,
        targetLanguage: targetLang.code,
        isFinal: true,
        mode: next,
      );
      if (_currentSession == null || _isStopping) return;
      if (ref.read(processingModeProvider) != next) return;
      final outText = translated.isNotEmpty ? translated : currentOrig;
      ref.read(currentTranslatedTextProvider.notifier).state = outText;
      if (_overlayService.isVisible) {
        await _overlayService.updateSubtitleText(
          originalText: currentOrig,
          translatedText: outText,
          displayMode: ref.read(captionModeProvider).name,
        );
      }
    }());
  }

  /// Majority-script language detector for zero-latency source resolution
  static String detectLanguageFromScript(String text, String fallback) {
    int ta = 0;
    int hi = 0;
    int te = 0;
    int kn = 0;
    int ja = 0;
    int ko = 0;
    int en = 0;

    for (final rune in text.runes) {
      if (rune >= 0x0B80 && rune <= 0x0BFF) {
        ta++;
      } else if (rune >= 0x0900 && rune <= 0x097F) {
        hi++;
      } else if (rune >= 0x0C00 && rune <= 0x0C7F) {
        te++;
      } else if (rune >= 0x0C80 && rune <= 0x0CFF) {
        kn++;
      } else if ((rune >= 0x3040 && rune <= 0x30FF) || (rune >= 0x4E00 && rune <= 0x9FFF)) {
        ja++;
      } else if ((rune >= 0xAC00 && rune <= 0xD7AF) || (rune >= 0x1100 && rune <= 0x11FF)) {
        ko++;
      } else if ((rune >= 0x41 && rune <= 0x5A) || (rune >= 0x61 && rune <= 0x7A)) {
        en++;
      }
    }

    final counts = <String, int>{
      'ta': ta,
      'hi': hi,
      'te': te,
      'kn': kn,
      'ja': ja,
      'ko': ko,
      'en': en,
    };

    String best = fallback;
    int bestCount = 0;
    counts.forEach((lang, count) {
      if (count > bestCount) {
        bestCount = count;
        best = lang;
      }
    });

    return bestCount > 0 ? best : fallback;
  }

  /// Checks if the detected script is compatible with the user's selected source language.
  /// Returns true if the text could plausibly be in the selected language.
  static bool isScriptCompatible(String detectedScript, String selectedLang) {
    if (selectedLang == 'auto') return true;
    // For non-Latin scripts, exact match is required
    if (selectedLang == 'ta' || selectedLang == 'hi' || selectedLang == 'te' ||
        selectedLang == 'kn' || selectedLang == 'ja' || selectedLang == 'ko') {
      return detectedScript == selectedLang;
    }
    // For English (Latin script): accept only Latin-detected text
    if (selectedLang == 'en') {
      return detectedScript == 'en';
    }
    return true;
  }

  /// Start a live captioning session
  Future<bool> startSession() async {
    final audioSource = ref.read(audioSourceProvider);
    final sourceLanguage = ref.read(sourceLanguageProvider);
    final targetLanguage = ref.read(targetLanguageProvider);
    final captionMode = ref.read(captionModeProvider);
    final subtitleStyle = ref.read(subtitleStyleProvider);

    ref.read(sessionStateProvider.notifier).state = SessionState.requestingPermission;

    // 1. Mandatory Runtime Microphone Permission (Required for both mic and playback capture)
    final micStatus = await Permission.microphone.status;
    if (!micStatus.isGranted) {
      final reqStatus = await Permission.microphone.request();
      if (!reqStatus.isGranted) {
        ref.read(sessionStateProvider.notifier).state = SessionState.idle;
        return false;
      }
    }

    // 2. Check & request overlay permission if needed
    final hasOverlay = await _overlayService.hasOverlayPermission();
    if (!hasOverlay) {
      final granted = await _overlayService.requestOverlayPermission();
      if (!granted) {
        final recheck = await _overlayService.hasOverlayPermission();
        if (!recheck) {
          ref.read(sessionStateProvider.notifier).state = SessionState.idle;
          return false;
        }
      }
    }

    // Generate initial live subtitle prompt
    final initialOriginal = audioSource == AudioSource.systemAudio
        ? 'Capturing Audio (${sourceLanguage.name})...'
        : 'Listening for ${sourceLanguage.name} speech...';
    final initialTranslated = audioSource == AudioSource.systemAudio
        ? 'Play any video in YouTube, MX Player, VLC, or browser'
        : 'Live Subtitles Ready';

    // Update state with initial prompt text
    ref.read(currentOriginalTextProvider.notifier).state = initialOriginal;
    ref.read(currentTranslatedTextProvider.notifier).state = initialTranslated;

    // Subscribe to model status updates (e.g. downloading non-English language pack on first playback use)
    await _modelStatusSubscription?.cancel();
    _modelStatusSubscription = _speechService.modelStatusStream.listen((event) async {
      final status = (event['status'] as String?) ?? '';
      final message = (event['message'] as String?) ?? '';
      final currentOrig = ref.read(currentOriginalTextProvider);
      final isWaiting = currentOrig.startsWith('Capturing') ||
          currentOrig.startsWith('Downloading') ||
          currentOrig.startsWith('AI Model') ||
          currentOrig.isEmpty;

      if (status == 'downloading' && message.isNotEmpty) {
        ref.read(currentOriginalTextProvider.notifier).state = message;
        if (_overlayService.isVisible) {
          await _overlayService.updateSubtitleText(
            originalText: message,
            translatedText: ref.read(currentTranslatedTextProvider),
            displayMode: ref.read(captionModeProvider).name,
          );
        }
      } else if ((status == 'error' || status == 'offline_speech_missing') &&
          message.isNotEmpty) {
        ref.read(currentTranslatedTextProvider.notifier).state = message;
        if (_overlayService.isVisible) {
          await _overlayService.updateSubtitleText(
            originalText: status == 'offline_speech_missing'
                ? 'Offline Speech Unavailable'
                : 'Speech Model Unavailable',
            translatedText: message,
            displayMode: ref.read(captionModeProvider).name,
          );
        }
      } else if (status == 'ready' && isWaiting) {
        ref.read(currentOriginalTextProvider.notifier).state = initialOriginal;
        if (_overlayService.isVisible) {
          await _overlayService.updateSubtitleText(
            originalText: initialOriginal,
            translatedText: initialTranslated,
            displayMode: ref.read(captionModeProvider).name,
          );
        }
      }
    });

    // Setup close subscription early
    _closeSubscription?.cancel();
    _closeSubscription = _overlayService.onCloseRequested.listen((_) {
      stopSession();
    });

    bool captureStarted = false;

    if (audioSource == AudioSource.systemAudio) {
      // Request MediaProjection capture FIRST so the Android permission dialog is never obscured by the overlay!
      try {
        captureStarted = await _audioCaptureService.startSystemAudioCapture();
      } catch (e) {
        debugPrint('System audio capture start error: $e');
        captureStarted = false;
      }

      if (!captureStarted) {
        await _modelStatusSubscription?.cancel();
        _modelStatusSubscription = null;
        ref.read(currentOriginalTextProvider.notifier).state = '';
        ref.read(currentTranslatedTextProvider.notifier).state = '';
        ref.read(sessionStateProvider.notifier).state = SessionState.error;
        return false;
      }

      // Now configure speech service for playback mode (disables mic SpeechRecognizer, starts Sherpa-ONNX playback ASR)
      final processingMode = ref.read(processingModeProvider);
      _translationService.setProcessingMode(processingMode);
      _speechService.setSourceLanguage(sourceLanguage.code);
      await _speechService.startListening(
        sourceLanguage.code,
        mode: 'playback',
        processingMode: processingMode.name,
      );

      // Show floating overlay cleanly after system MediaProjection is granted & capturing
      await _overlayService.showOverlay(
        subtitleStyle,
        initialOriginalText: initialOriginal,
        initialTranslatedText: initialTranslated,
        displayMode: captionMode.name,
        isDarkMode: ref.read(themeModeProvider) == ThemeMode.dark,
      );
    } else {
      // Microphone mode - preserved intact
      await _overlayService.showOverlay(
        subtitleStyle,
        initialOriginalText: initialOriginal,
        initialTranslatedText: initialTranslated,
        displayMode: captionMode.name,
        isDarkMode: ref.read(themeModeProvider) == ThemeMode.dark,
      );

      try {
        captureStarted = await _audioCaptureService.startMicrophoneCapture();
      } catch (e) {
        debugPrint('Microphone capture start error: $e');
        captureStarted = false;
      }

      if (!captureStarted) {
        await _overlayService.hideOverlay();
        await _modelStatusSubscription?.cancel();
        _modelStatusSubscription = null;
        ref.read(currentOriginalTextProvider.notifier).state = '';
        ref.read(currentTranslatedTextProvider.notifier).state = '';
        ref.read(sessionStateProvider.notifier).state = SessionState.error;
        return false;
      }

      // Configure and start real native speech recognition engine for microphone mode
      final processingMode = ref.read(processingModeProvider);
      _translationService.setProcessingMode(processingMode);
      _speechService.setSourceLanguage(sourceLanguage.code);
      await _speechService.startListening(
        sourceLanguage.code,
        mode: 'mic',
        processingMode: processingMode.name,
      );
    }

    // Create session
    _currentSession = CaptionSession(
      id: _uuid.v4(),
      startTime: DateTime.now(),
      sourceLanguageCode: sourceLanguage.code,
      targetLanguageCode: targetLanguage.code,
      captionMode: captionMode,
      audioSource: audioSource,
      state: SessionState.capturing,
    );

    // Save session to database
    await _databaseService.insertSession(_currentSession!);

    // Reset subtitle synchronizer for overlapping segments & timeline alignment
    _subtitleSynchronizer.reset();
    _lastPartialTransTimeMs = 0;

    // Listen for speech transcription events
    _transcriptionSubscription =
        _speechService.transcriptionStream.listen((result) async {
      if (_currentSession == null || _isStopping) return;
      final rawText = result.text.trim();
      if (rawText.isEmpty) return;

      // Stage 7 overlap deduplication for overlapping audio windows
      final dedupedRaw = result.isFinal
          ? _subtitleSynchronizer.deduplicateOverlap(
              rawText,
              startMs: result.startMs,
              overlapMs: result.overlapMs,
              isFinal: true,
            )
          : rawText;
      if (result.isFinal && dedupedRaw.isEmpty) {
        _subtitleSynchronizer.recordFinalCommitted(rawText, endMs: result.endMs);
        return;
      }

      final seq = _subtitleSynchronizer.nextSequence();
      final currentMode = ref.read(captionModeProvider);

      // Dynamically read active source & target languages
      final activeSourceLang = ref.read(sourceLanguageProvider);
      final activeTargetLang = ref.read(targetLanguageProvider);

      String effectiveSource = activeSourceLang.code;
      if (effectiveSource == 'auto') {
        effectiveSource = detectLanguageFromScript(
          dedupedRaw,
          result.language.isNotEmpty && result.language != 'auto' ? result.language : 'en',
        );
      } else {
        // When source language is explicitly selected, validate that the transcribed
        // text script matches the selected language. Discard mismatched output to
        // prevent garbled wrong-language transcriptions from appearing.
        final detectedScript = detectLanguageFromScript(dedupedRaw, effectiveSource);
        if (!isScriptCompatible(detectedScript, effectiveSource)) {
          return; // Silently discard wrong-language transcription
        }
      }

      // Always strictly honor the user's selected target language (never override to another language).
      final String effectiveTarget = activeTargetLang.code;

      // Avoid microphone feedback loop while TTS is actively speaking the same language
      if (audioSource == AudioSource.microphone &&
          ref.read(ttsEnabledProvider) &&
          _ttsService.isInEchoCooldown &&
          effectiveSource == effectiveTarget) {
        return;
      }

      // Format original spoken text for grammatical subtitle display and optimal translation
      final displayText = (effectiveSource == 'en')
          ? formatSpeechTextForTranslation(dedupedRaw, isFinal: result.isFinal)
          : dedupedRaw;

      // Provide instantaneous visual feedback for spoken original text (0ms latency live typing)
      ref.read(currentOriginalTextProvider.notifier).state = displayText;

      final currentTrans = ref.read(currentTranslatedTextProvider);
      final isPrompt = _isWaitingPrompt(currentTrans);

      if (!result.isFinal) {
        // Live partial typing: keep prior smooth translation visible rather than reverting to '...'
        final displayTrans = isPrompt ? '...' : (currentTrans.isNotEmpty ? currentTrans : '...');
        await _overlayService.updateSubtitleText(
          originalText: displayText,
          translatedText: displayTrans,
          displayMode: ref.read(captionModeProvider).name,
          startMs: result.startMs,
          endMs: result.endMs,
          sequence: seq,
        );

        if (effectiveSource == effectiveTarget) {
          if (_currentSession == null || _isStopping) return;
          if (_subtitleSynchronizer.shouldApplyUpdate(seq, isFinal: false)) {
            ref.read(currentTranslatedTextProvider.notifier).state = displayText;
            await _overlayService.updateSubtitleText(
              originalText: displayText,
              translatedText: displayText,
              displayMode: ref.read(captionModeProvider).name,
              startMs: result.startMs,
              endMs: result.endMs,
              sequence: seq,
            );
          }
          return;
        }

        // Require at least 2 words (or 3 chars for unspaced non-Latin scripts like JA/KO) in playback mode
        final hasNonLatin = RegExp(r'[^\x00-\x7F]').hasMatch(dedupedRaw);
        final words = dedupedRaw.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
        if (audioSource == AudioSource.systemAudio &&
            (hasNonLatin ? dedupedRaw.length < 3 : words.length < 2)) {
          return;
        }

        Future<void> doTranslate() async {
          if (_isTranslating || _currentSession == null || _isStopping) return;
          _isTranslating = true;
          _lastPartialTransTimeMs = DateTime.now().millisecondsSinceEpoch;
          try {
            final currentTargetCode = ref.read(targetLanguageProvider).code;
            final interimTranslated = await _translationService.translateText(
              text: displayText,
              sourceLanguage: effectiveSource,
              targetLanguage: currentTargetCode,
              isFinal: false,
              mode: ref.read(processingModeProvider),
            );
            if (_currentSession == null || _isStopping) return;
            if (ref.read(targetLanguageProvider).code != currentTargetCode) return;
            if (ref.read(sourceLanguageProvider).code != activeSourceLang.code) return;
            // Apply partial translation if no Final arrived and it is newer than the last applied sequence
            if (interimTranslated.isNotEmpty &&
                _subtitleSynchronizer.shouldApplyUpdate(seq, isFinal: false)) {
              final syncPacket = _subtitleSynchronizer.buildSynchronizedPacket(
                sequence: seq,
                originalText: displayText,
                translatedText: interimTranslated,
                sourceLanguage: effectiveSource,
                targetLanguage: currentTargetCode,
                startMs: result.startMs,
                endMs: result.endMs,
                isFinal: false,
              );
              ref.read(currentTranslatedTextProvider.notifier).state = syncPacket.translatedText;
              await _overlayService.updateSubtitleText(
                originalText: syncPacket.originalText,
                translatedText: syncPacket.translatedText,
                displayMode: ref.read(captionModeProvider).name,
                startMs: syncPacket.startMs,
                endMs: syncPacket.endMs,
                sequence: syncPacket.sequence,
                displayDurationMs: syncPacket.displayDurationMs,
              );
            }
          } catch (_) {
          } finally {
            _isTranslating = false;
          }
        }

        // Throttle + trailing edge so long continuous sentences STILL translate every ~650ms without starvation or 429 spam!
        _partialDebounceTimer?.cancel();
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        if (nowMs - _lastPartialTransTimeMs >= 650 && !_isTranslating) {
          doTranslate();
        } else {
          _partialDebounceTimer = Timer(const Duration(milliseconds: 450), () {
            if (seq >= _subtitleSynchronizer.latestFinalSeq &&
                _currentSession != null &&
                !_isStopping) {
              doTranslate();
            }
          });
        }
      } else {
        // Complete sentence (Final): Cancel partial timer and lock highest Final seq
        _partialDebounceTimer?.cancel();
        _subtitleSynchronizer.markFinalDispatched(seq);

        String translated = '';
        if (effectiveSource == effectiveTarget) {
          translated = displayText;
        } else {
          translated = await _translationService.translateText(
            text: displayText,
            sourceLanguage: effectiveSource,
            targetLanguage: effectiveTarget,
            isFinal: true,
            mode: ref.read(processingModeProvider),
          );
        }

        if (_currentSession == null || _isStopping) return;

        // If user switched target language while translation was in-flight, re-translate for the newly selected target
        final latestTargetCode = ref.read(targetLanguageProvider).code;
        String finalTarget = effectiveTarget;
        if (latestTargetCode != effectiveTarget) {
          finalTarget = latestTargetCode;
          translated = effectiveSource == finalTarget
              ? displayText
              : await _translationService.translateText(
                  text: displayText,
                  sourceLanguage: effectiveSource,
                  targetLanguage: finalTarget,
                  isFinal: true,
                  mode: ref.read(processingModeProvider),
                );
          if (_currentSession == null || _isStopping) return;
        }

        if (translated.isEmpty) {
          translated = displayText;
        }

        // Always persist every final caption entry to SQLite history
        if (_currentSession != null) {
          final entry = CaptionEntry(
            id: _uuid.v4(),
            originalText: displayText,
            translatedText: translated,
            sourceLanguage: effectiveSource,
            targetLanguage: finalTarget,
            timestamp: DateTime.now(),
            confidence: result.confidence,
          );
          await _databaseService.insertCaption(_currentSession!.id, entry);
        }

        if (_currentSession == null || _isStopping) return;
        if (ref.read(sourceLanguageProvider).code != activeSourceLang.code) return;

        // Record tail text + end timestamp for next overlapping segment deduplication
        _subtitleSynchronizer.recordFinalCommitted(rawText, endMs: result.endMs);

        // Stage 7 & 8: Only update live display/overlay if monotonic sequence wins
        if (_subtitleSynchronizer.shouldApplyUpdate(seq, isFinal: true)) {
          final syncPacket = _subtitleSynchronizer.buildSynchronizedPacket(
            sequence: seq,
            originalText: displayText,
            translatedText: translated,
            sourceLanguage: effectiveSource,
            targetLanguage: finalTarget,
            startMs: result.startMs,
            endMs: result.endMs,
            isFinal: true,
          );
          ref.read(currentOriginalTextProvider.notifier).state = syncPacket.originalText;
          ref.read(currentTranslatedTextProvider.notifier).state = syncPacket.translatedText;
          await _overlayService.updateSubtitleText(
            originalText: syncPacket.originalText,
            translatedText: syncPacket.translatedText,
            displayMode: currentMode.name,
            startMs: syncPacket.startMs,
            endMs: syncPacket.endMs,
            sequence: syncPacket.sequence,
            displayDurationMs: syncPacket.displayDurationMs,
          );
          if (ref.read(ttsEnabledProvider) && !_isWaitingPrompt(syncPacket.translatedText)) {
            unawaited(_ttsService.speak(syncPacket.translatedText, languageCode: finalTarget));
          }
        }
      }
    });

    // Listen for incoming audio bytes for VAD / waveform HUD
    _audioSubscription = _audioCaptureService.audioStream.listen(_onAudioData);

    // Listen for on-screen overlay close button tap
    _closeSubscription?.cancel();
    _closeSubscription = _overlayService.onCloseRequested.listen((_) {
      stopSession();
    });

    ref.read(sessionStateProvider.notifier).state = SessionState.capturing;

    // Duration timer for active session
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      // Session duration updates
    });

    return true;
  }

  /// Stop the current session
  Future<void> stopSession() async {
    if (_isStopping) return;
    _isStopping = true;
    ref.read(sessionStateProvider.notifier).state = SessionState.stopping;

    _durationTimer?.cancel();
    _durationTimer = null;

    _partialDebounceTimer?.cancel();
    _partialDebounceTimer = null;
    _isTranslating = false;

    await _audioSubscription?.cancel();
    _audioSubscription = null;

    await _transcriptionSubscription?.cancel();
    _transcriptionSubscription = null;

    await _modelStatusSubscription?.cancel();
    _modelStatusSubscription = null;

    await _speechService.stopListening();
    _speechService.reset();
    _subtitleSynchronizer.reset();
    await _ttsService.stop();

    await _audioCaptureService.stopCapture();
    await _closeSubscription?.cancel();
    _closeSubscription = null;
    await _overlayService.hideOverlay();

    if (_currentSession != null) {
      _currentSession = _currentSession!.copyWith(
        endTime: DateTime.now(),
        state: SessionState.idle,
      );
      await _databaseService.updateSession(_currentSession!);
    }

    _currentSession = null;
    _isStopping = false;

    ref.read(sessionStateProvider.notifier).state = SessionState.idle;
    ref.read(currentOriginalTextProvider.notifier).state = '';
    ref.read(currentTranslatedTextProvider.notifier).state = '';
  }

  /// Handle incoming audio data chunks
  void _onAudioData(List<int> audioData) {
    if (!_audioCaptureService.isCapturing) return;

    _speechService.processAudioChunk(audioData);
  }

  /// Handle status changes from native audio capture
  void _onStatusChange(String status) {
    if (status == 'stopped') {
      if (_currentSession != null && !_isStopping) {
        stopSession();
      } else {
        ref.read(sessionStateProvider.notifier).state = SessionState.idle;
      }
    } else if (status.startsWith('error:')) {
      ref.read(sessionStateProvider.notifier).state = SessionState.error;
    } else if (status == 'capturing') {
      ref.read(sessionStateProvider.notifier).state = SessionState.capturing;
    }
  }

  /// Add a new caption entry to the current session
  Future<void> addCaption(
    String originalText,
    String? translatedText,
    String sourceLanguage,
    String? targetLanguage,
    double? confidence, {
    bool isFinal = true,
  }) async {
    if (_currentSession == null) return;

    if (isFinal) {
      final entry = CaptionEntry(
        id: _uuid.v4(),
        originalText: originalText,
        translatedText: translatedText,
        sourceLanguage: sourceLanguage,
        targetLanguage: targetLanguage,
        timestamp: DateTime.now(),
        confidence: confidence,
      );
      await _databaseService.insertCaption(_currentSession!.id, entry);
    }

    // Update displayed text in Riverpod state for live dashboard preview
    ref.read(currentOriginalTextProvider.notifier).state = originalText;
    if (translatedText != null) {
      ref.read(currentTranslatedTextProvider.notifier).state = translatedText;
    }

    // Update floating overlay
    final captionMode = ref.read(captionModeProvider);
    await _overlayService.updateSubtitleText(
      originalText: originalText,
      translatedText: translatedText,
      displayMode: captionMode.name,
    );
  }

  void dispose() {
    _durationTimer?.cancel();
    _partialDebounceTimer?.cancel();
    _audioSubscription?.cancel();
    _transcriptionSubscription?.cancel();
    _modelStatusSubscription?.cancel();
    _statusSubscription?.cancel();
    _closeSubscription?.cancel();
    _modeChangedSubscription?.cancel();
    _themeModeChangedSubscription?.cancel();
    _sourceLangSub?.close();
    _targetLangSub?.close();
    _captionModeSub?.close();
    _styleSub?.close();
    _processingModeSub?.close();
    _ttsEnabledSub?.close();
    _themeModeSub?.close();
    _speechService.stopListening();
    unawaited(_ttsService.stop());
    _audioCaptureService.dispose();
    _overlayService.dispose();
  }
}

/// Provider for the session manager
final sessionManagerProvider = Provider<SessionManager>((ref) {
  final manager = SessionManager(ref);
  ref.onDispose(() => manager.dispose());
  return manager;
});
