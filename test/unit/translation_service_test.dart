import 'package:flutter_test/flutter_test.dart';
import 'package:livelingo/services/translation_service.dart';

void main() {
  group('TranslationService & Engine Tests', () {
    late TranslationService service;
    late LocalNeuralTranslationEngine engine;

    setUp(() {
      service = TranslationService();
      engine = LocalNeuralTranslationEngine();
    });

    test('Engine supports all primary language pairs', () {
      expect(engine.supportsPair('en', 'ta'), isTrue);
      expect(engine.supportsPair('en', 'hi'), isTrue);
      expect(engine.supportsPair('en', 'te'), isTrue);
      expect(engine.supportsPair('en', 'kn'), isTrue);
      expect(engine.supportsPair('en', 'ja'), isTrue);
      expect(engine.supportsPair('en', 'ko'), isTrue);
      expect(engine.supportsPair('ja', 'ta'), isTrue);
      expect(engine.supportsPair('ja', 'en'), isTrue);
      expect(engine.supportsPair('hi', 'ta'), isTrue);
      expect(engine.supportsPair('ta', 'en'), isTrue);
      expect(engine.supportsPair('te', 'ta'), isTrue);
      expect(engine.supportsPair('kn', 'en'), isTrue);
    });

    test('English to Tamil translation translates key phrases correctly', () async {
      final result1 = await service.translateText(
        text: 'hello',
        sourceLanguage: 'en',
        targetLanguage: 'ta',
      );
      expect(result1, contains('வணக்கம்'));

      final result2 = await service.translateText(
        text: 'thank you',
        sourceLanguage: 'en',
        targetLanguage: 'ta',
      );
      expect(result2, contains('நன்றி'));
    });

    test('English to Telugu and Kannada translates key phrases correctly', () async {
      // Test offline neural engine dictionary mapping
      final offlineTe = await engine.translate(
        text: 'hello',
        sourceLanguage: 'en',
        targetLanguage: 'te',
      );
      expect(offlineTe, equals('నమస్కారం'));

      final offlineKn = await engine.translate(
        text: 'hello',
        sourceLanguage: 'en',
        targetLanguage: 'kn',
      );
      expect(offlineKn, equals('ನಮಸ್ಕಾರ'));

      // Test full TranslationService pipeline (online with tier fallback)
      final resultTe = await service.translateText(
        text: 'hello',
        sourceLanguage: 'en',
        targetLanguage: 'te',
      );
      expect(resultTe.isNotEmpty, isTrue);
      expect(resultTe == 'నమస్కారం' || resultTe == 'హలో', isTrue);

      final resultKn = await service.translateText(
        text: 'hello',
        sourceLanguage: 'en',
        targetLanguage: 'kn',
      );
      expect(resultKn.isNotEmpty, isTrue);
      expect(resultKn == 'ನಮಸ್ಕಾರ' || resultKn == 'ಹಲೋ', isTrue);
    });

    test('Japanese to Tamil translates greeting correctly', () async {
      final result = await service.translateText(
        text: 'こんにちは',
        sourceLanguage: 'ja',
        targetLanguage: 'ta',
      );
      expect(result, contains('வணக்கம்'));
    });

    test('Identical source and target returns original text without processing', () async {
      const original = 'Keep original subtitles';
      final result = await service.translateText(
        text: original,
        sourceLanguage: 'en',
        targetLanguage: 'en',
      );
      expect(result, equals(original));
    });

    test('Empty text handling returns empty string gracefully', () async {
      final result = await service.translateText(
        text: '   ',
        sourceLanguage: 'en',
        targetLanguage: 'ta',
      );
      expect(result.trim(), isEmpty);
    });

    test('Speech formatter preserves non-Latin scripts and formats English contractions', () {
      expect(
        formatSpeechTextForTranslation('dont worry im coming now', isFinal: true),
        equals("Don't worry I'm coming now."),
      );
      expect(
        formatSpeechTextForTranslation('how are you', isFinal: true),
        equals('How are you?'),
      );
      expect(
        formatSpeechTextForTranslation('வணக்கம்', isFinal: true),
        equals('வணக்கம்'),
      );
      expect(
        formatSpeechTextForTranslation('Wait what…', isFinal: true),
        equals('Wait what…'),
      );
    });

    test('Offline neural engine avoids mixed-language word salad on partial matches', () async {
      final partial = await engine.translate(
        text: 'hello my dear friend',
        sourceLanguage: 'en',
        targetLanguage: 'ta',
      );
      expect(partial, equals('hello my dear friend'));

      final full = await engine.translate(
        text: 'hello yes',
        sourceLanguage: 'en',
        targetLanguage: 'ta',
      );
      expect(full, equals('வணக்கம் ஆம்'));
    });
  });
}

