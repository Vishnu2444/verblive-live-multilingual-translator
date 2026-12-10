// App-wide constants
class AppConstants {
  AppConstants._();

  static const String appName = 'VerbLive';
  static const String appVersion = '1.0.0';
  static const String appDescription =
      'Real-time multilingual captions and translation';

  // Audio settings
  static const int sampleRate = 16000;
  static const int channelCount = 1; // Mono
  static const int bitsPerSample = 16;
  static const int audioChunkDurationMs = 3000;
  static const int audioOverlapMs = 500;
  static const int audioBufferSize = sampleRate * 2; // 2 seconds buffer

  // Subtitle defaults
  static const double defaultFontSize = 18.0;
  static const double minFontSize = 12.0;
  static const double maxFontSize = 36.0;
  static const double defaultOverlayWidth = 0.9; // 90% of screen width
  static const double defaultOverlayOpacity = 0.7;
  static const double defaultOverlayBottom = 100.0;

  // Platform channel
  static const String audioChannelName = 'com.livelingo/audio_capture';
  static const String overlayChannelName = 'com.livelingo/overlay';
  static const String speechChannelName = 'com.livelingo/speech';
  static const String ttsChannelName = 'com.livelingo/tts';

  // Database
  static const String dbName = 'livelingo.db';
  static const int dbVersion = 1;
}

