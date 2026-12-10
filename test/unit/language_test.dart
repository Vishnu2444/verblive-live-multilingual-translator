import 'package:flutter_test/flutter_test.dart';
import 'package:livelingo/core/constants/language_constants.dart';

void main() {
  group('Language Coverage & Resolution Tests', () {
    test('All initial required languages are present', () {
      final codes = LanguageConstants.allLanguages.map((l) => l.code).toList();
      expect(codes, containsAll(['en', 'ta', 'hi', 'te', 'kn', 'ja', 'ko']));
    });

    test('Source languages include Auto Detect', () {
      expect(LanguageConstants.sourceLanguages.first.code, equals('auto'));
    });

    test('Target languages contain supported Indian and Asian languages', () {
      final targetCodes =
          LanguageConstants.targetLanguages.map((l) => l.code).toList();
      expect(targetCodes, contains('ta')); // Tamil
      expect(targetCodes, contains('hi')); // Hindi
      expect(targetCodes, contains('te')); // Telugu
      expect(targetCodes, contains('kn')); // Kannada
      expect(targetCodes, contains('ja')); // Japanese
      expect(targetCodes, contains('ko')); // Korean
      expect(targetCodes, contains('en')); // English
    });

    test('Language fromCode resolution works accurately', () {
      final tamil = LanguageConstants.fromCode('ta');
      expect(tamil, isNotNull);
      expect(tamil!.name, equals('Tamil'));
      expect(tamil.nativeName, equals('தமிழ்'));

      final telugu = LanguageConstants.fromCode('te');
      expect(telugu, isNotNull);
      expect(telugu!.name, equals('Telugu'));
      expect(telugu.nativeName, equals('తెలుగు'));

      final kannada = LanguageConstants.fromCode('kn');
      expect(kannada, isNotNull);
      expect(kannada!.name, equals('Kannada'));
      expect(kannada.nativeName, equals('ಕನ್ನಡ'));

      final japanese = LanguageConstants.fromCode('ja');
      expect(japanese, isNotNull);
      expect(japanese!.name, equals('Japanese'));
      expect(japanese.nativeName, equals('日本語'));

      final auto = LanguageConstants.fromCode('auto');
      expect(auto, isNotNull);
      expect(auto!.code, equals('auto'));

      final unknown = LanguageConstants.fromCode('xyz');
      expect(unknown, isNull);
    });
  });
}

