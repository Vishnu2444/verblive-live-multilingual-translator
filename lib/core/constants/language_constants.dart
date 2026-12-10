/// Supported languages for LiveLingo
class SupportedLanguage {
  final String code;
  final String name;
  final String nativeName;
  final String flag;
  final bool supportsRecognition;
  final bool supportsTranslation;

  const SupportedLanguage({
    required this.code,
    required this.name,
    required this.nativeName,
    required this.flag,
    this.supportsRecognition = true,
    this.supportsTranslation = true,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SupportedLanguage &&
          runtimeType == other.runtimeType &&
          code == other.code;

  @override
  int get hashCode => code.hashCode;
}

class LanguageConstants {
  LanguageConstants._();

  static const auto = SupportedLanguage(
    code: 'auto',
    name: 'Auto Detect',
    nativeName: 'Auto',
    flag: '🌐',
    supportsTranslation: false,
  );

  static const english = SupportedLanguage(
    code: 'en',
    name: 'English',
    nativeName: 'English',
    flag: '🇬🇧',
  );

  static const tamil = SupportedLanguage(
    code: 'ta',
    name: 'Tamil',
    nativeName: 'தமிழ்',
    flag: '🇮🇳',
  );

  static const hindi = SupportedLanguage(
    code: 'hi',
    name: 'Hindi',
    nativeName: 'हिन्दी',
    flag: '🇮🇳',
  );

  static const telugu = SupportedLanguage(
    code: 'te',
    name: 'Telugu',
    nativeName: 'తెలుగు',
    flag: '🇮🇳',
  );

  static const kannada = SupportedLanguage(
    code: 'kn',
    name: 'Kannada',
    nativeName: 'ಕನ್ನಡ',
    flag: '🇮🇳',
  );

  static const japanese = SupportedLanguage(
    code: 'ja',
    name: 'Japanese',
    nativeName: '日本語',
    flag: '🇯🇵',
  );

  static const korean = SupportedLanguage(
    code: 'ko',
    name: 'Korean',
    nativeName: '한국어',
    flag: '🇰🇷',
  );

  static const List<SupportedLanguage> allLanguages = [
    english,
    tamil,
    hindi,
    telugu,
    kannada,
    japanese,
    korean,
  ];

  static const List<SupportedLanguage> sourceLanguages = [
    auto,
    english,
    tamil,
    hindi,
    telugu,
    kannada,
    japanese,
    korean,
  ];

  static const List<SupportedLanguage> targetLanguages = [
    english,
    tamil,
    hindi,
    telugu,
    kannada,
    japanese,
    korean,
  ];

  static SupportedLanguage? fromCode(String code) {
    if (code == 'auto') return auto;
    try {
      return allLanguages.firstWhere((l) => l.code == code);
    } catch (_) {
      return null;
    }
  }
}

