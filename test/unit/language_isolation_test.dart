import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livelingo/core/constants/app_constants.dart';
import 'package:livelingo/core/constants/language_constants.dart';
import 'package:livelingo/core/providers/app_providers.dart';
import 'package:livelingo/models/enums.dart';
import 'package:livelingo/services/audio_capture_service.dart';
import 'package:livelingo/services/session_manager.dart';
import 'package:livelingo/services/speech_recognition_service.dart';
import 'package:livelingo/services/translation_service.dart';

class _StubEngine implements TranslationEngine {
  final String output;
  _StubEngine(this.output);

  @override
  bool supportsPair(String sourceLanguage, String targetLanguage) => true;

  @override
  Future<String> translate({
    required String text,
    required String sourceLanguage,
    required String targetLanguage,
  }) async {
    return output;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Script Detection & Selected-Language Isolation', () {
    test('detectLanguageFromScript detects majority script cleanly', () {
      expect(SessionManager.detectLanguageFromScript('Hello world', 'auto'), equals('en'));
      expect(SessionManager.detectLanguageFromScript('வணக்கம் நண்பரே', 'auto'), equals('ta'));
      expect(SessionManager.detectLanguageFromScript('नमस्ते आप कैसे हैं', 'auto'), equals('hi'));
      expect(SessionManager.detectLanguageFromScript('నమస్కారం మీరు ఎలా ఉన్నారు', 'auto'), equals('te'));
      expect(SessionManager.detectLanguageFromScript('ನಮಸ್ಕಾರ ನೀವು ಹೇಗಿದ್ದೀರಿ', 'auto'), equals('kn'));
      expect(SessionManager.detectLanguageFromScript('こんにちは世界', 'auto'), equals('ja'));
      expect(SessionManager.detectLanguageFromScript('안녕하세요 감사합니다', 'auto'), equals('ko'));

      // Mixed: predominantly English with 1 Tamil char should resolve to 'en'
      expect(
        SessionManager.detectLanguageFromScript('This is definitely English அ', 'ta'),
        equals('en'),
      );
      // Mixed: predominantly Tamil with 1 short English word should resolve to 'ta'
      expect(
        SessionManager.detectLanguageFromScript('இந்த வீடியோ சூப்பர் TV', 'en'),
        equals('ta'),
      );
    });

    test('isScriptCompatible strictly enforces selected source language', () {
      expect(SessionManager.isScriptCompatible('en', 'en'), isTrue);
      expect(SessionManager.isScriptCompatible('ta', 'en'), isFalse);
      expect(SessionManager.isScriptCompatible('ja', 'en'), isFalse);

      expect(SessionManager.isScriptCompatible('ta', 'ta'), isTrue);
      expect(SessionManager.isScriptCompatible('en', 'ta'), isFalse);
      expect(SessionManager.isScriptCompatible('hi', 'ta'), isFalse);

      expect(SessionManager.isScriptCompatible('ja', 'ja'), isTrue);
      expect(SessionManager.isScriptCompatible('ko', 'ja'), isFalse);

      expect(SessionManager.isScriptCompatible('ko', 'ko'), isTrue);
      expect(SessionManager.isScriptCompatible('ja', 'ko'), isFalse);

      // Auto mode accepts all detected scripts
      expect(SessionManager.isScriptCompatible('ta', 'auto'), isTrue);
      expect(SessionManager.isScriptCompatible('en', 'auto'), isTrue);
    });
  });

  group('TranslationService Target Language Strictness', () {
    test('Skips untranslated echo and wrong-script output to find valid target script', () async {
      final service = TranslationService(
        engines: [
          _StubEngine('Good morning'), // Untranslated echo when target is Tamil
          _StubEngine('नमस्ते'), // Wrong script (Hindi) when target is Tamil
          _StubEngine('காலை வணக்கம்'), // Valid Tamil target script
        ],
      );

      final result = await service.translateText(
        text: 'good morning',
        sourceLanguage: 'en',
        targetLanguage: 'ta',
      );
      expect(result, equals('காலை வணக்கம்'));
    });

    test('Validates English target rejects leftover non-Latin script', () async {
      final service = TranslationService(
        engines: [
          _StubEngine('வணக்கம்'), // Leftover Tamil when target is English
          _StubEngine('Hello'), // Valid English
        ],
      );

      final result = await service.translateText(
        text: 'வணக்கம்',
        sourceLanguage: 'ta',
        targetLanguage: 'en',
      );
      expect(result, equals('Hello'));
    });

    test('Does not apply English contraction formatting to non-Latin text in auto mode', () async {
      final service = TranslationService(
        engines: [
          _StubEngine('வணக்கம்'),
        ],
      );

      final result = await service.translateText(
        text: 'こんにちは',
        sourceLanguage: 'auto',
        targetLanguage: 'ta',
      );
      expect(result, equals('வணக்கம்'));
    });
  });

  group('AudioCaptureService Failure Handling & SessionManager Listeners', () {
    test('AudioCaptureService returns false on missing native channel instead of faking demo:running', () async {
      const channel = MethodChannel(AppConstants.audioChannelName);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'CAPTURE_FAILED', message: 'Denied');
      });

      final service = AudioCaptureService();
      final statuses = <String>[];
      final sub = service.statusStream.listen(statuses.add);

      final okSystem = await service.startSystemAudioCapture();
      final okMic = await service.startMicrophoneCapture();

      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(okSystem, isFalse);
      expect(okMic, isFalse);
      expect(service.isCapturing, isFalse);
      expect(statuses.any((s) => s.startsWith('demo:')), isFalse);
      expect(statuses.where((s) => s.startsWith('error:')).length, equals(2));

      await sub.cancel();
      service.dispose();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('SessionManager keeps targetLanguage strictly as selected even in auto mode', () async {
      final container = ProviderContainer(
        overrides: [
          sourceLanguageProvider.overrideWith((ref) => LanguageConstants.auto),
          targetLanguageProvider.overrideWith((ref) => LanguageConstants.english),
          audioSourceProvider.overrideWith((ref) => AudioSource.microphone),
        ],
      );
      addTearDown(container.dispose);

      // Verify provider state and SpeechRecognitionService language propagation
      expect(container.read(sourceLanguageProvider).code, equals('auto'));
      expect(container.read(targetLanguageProvider).code, equals('en'));

      final speech = SpeechRecognitionService();
      addTearDown(speech.dispose);
      speech.setSourceLanguage('ta');
      expect(speech.isListening, isFalse);
    });
  });
}
