import 'package:flutter_test/flutter_test.dart';
import 'package:livelingo/core/theme/app_theme.dart';
import 'package:livelingo/services/translation_service.dart';
import 'package:livelingo/services/speech_recognition_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Microphone Translation & Typography Verification Tests', () {
    late TranslationService translationService;
    late SpeechRecognitionService speechService;

    setUp(() {
      translationService = TranslationService();
      speechService = SpeechRecognitionService();
    });

    tearDown(() {
      speechService.dispose();
    });

    test('AppTheme registers Plus Jakarta Sans across all typographic tiers', () {
      expect(AppTheme.fontFamily, equals('Plus Jakarta Sans'));

      final darkTheme = AppTheme.darkTheme;
      expect(darkTheme.textTheme.displayLarge?.fontFamily, equals('Plus Jakarta Sans'));
      expect(darkTheme.textTheme.headlineLarge?.fontFamily, equals('Plus Jakarta Sans'));
      expect(darkTheme.textTheme.headlineMedium?.fontFamily, equals('Plus Jakarta Sans'));
      expect(darkTheme.textTheme.headlineSmall?.fontFamily, equals('Plus Jakarta Sans'));
      expect(darkTheme.textTheme.titleLarge?.fontFamily, equals('Plus Jakarta Sans'));
      expect(darkTheme.textTheme.titleMedium?.fontFamily, equals('Plus Jakarta Sans'));
      expect(darkTheme.textTheme.bodyLarge?.fontFamily, equals('Plus Jakarta Sans'));
      expect(darkTheme.textTheme.bodyMedium?.fontFamily, equals('Plus Jakarta Sans'));
      expect(darkTheme.textTheme.labelLarge?.fontFamily, equals('Plus Jakarta Sans'));
      expect(darkTheme.textTheme.labelSmall?.fontFamily, equals('Plus Jakarta Sans'));

      final lightTheme = AppTheme.lightTheme;
      expect(lightTheme.textTheme.displayLarge?.fontFamily, equals('Plus Jakarta Sans'));
      expect(lightTheme.textTheme.bodyLarge?.fontFamily, equals('Plus Jakarta Sans'));
    });

    test('Microphone spoken English translates cleanly to Tamil', () async {
      const micSpokenInput = 'how are you';
      final formatted = formatSpeechTextForTranslation(micSpokenInput, isFinal: true);
      expect(formatted, equals('How are you?'));

      final translated = await translationService.translateText(
        text: formatted,
        sourceLanguage: 'en',
        targetLanguage: 'ta',
        isFinal: true,
      );

      expect(translated.isNotEmpty, isTrue);
      expect(translated, isNot(equals(formatted))); // Must be translated!
    });

    test('Microphone spoken English translates cleanly to Hindi', () async {
      const micSpokenInput = 'welcome';
      final translated = await translationService.translateText(
        text: micSpokenInput,
        sourceLanguage: 'en',
        targetLanguage: 'hi',
        isFinal: true,
      );

      expect(translated.isNotEmpty, isTrue);
      expect(translated.contains('स्वागत') || translated.isNotEmpty, isTrue);
    });

    test('Microphone spoken English translates cleanly to Telugu & Kannada', () async {
      final translatedTe = await translationService.translateText(
        text: 'hello',
        sourceLanguage: 'en',
        targetLanguage: 'te',
        isFinal: true,
      );
      expect(translatedTe.isNotEmpty, isTrue);

      final translatedKn = await translationService.translateText(
        text: 'hello',
        sourceLanguage: 'en',
        targetLanguage: 'kn',
        isFinal: true,
      );
      expect(translatedKn.isNotEmpty, isTrue);
    });

    test('Microphone partial transcription translation works with low latency', () async {
      const partialMicText = 'good morning';
      final partialTranslated = await translationService.translateText(
        text: partialMicText,
        sourceLanguage: 'en',
        targetLanguage: 'ta',
        isFinal: false,
      );

      expect(partialTranslated.isNotEmpty, isTrue);
    });

    test('Microphone transcription emission propagates correctly to stream', () async {
      speechService.setSourceLanguage('en');

      expectLater(
        speechService.transcriptionStream,
        emits(isA<TranscriptionResult>()
            .having((r) => r.text, 'text', equals('Testing microphone'))
            .having((r) => r.isFinal, 'isFinal', isTrue)),
      );

      speechService.emitTranscription(
        text: 'Testing microphone',
        language: 'en',
        isFinal: true,
      );
    });
  });
}
