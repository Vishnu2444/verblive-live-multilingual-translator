import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/enums.dart';
import '../../models/subtitle_style.dart';
import '../../core/constants/language_constants.dart';

/// Persists user UI theme and processing preferences locally.
class AppPreferences {
  AppPreferences._();

  static const _keyThemeMode = 'pref_theme_mode';
  static const _keyVisualPalette = 'pref_visual_palette';
  static const _keyProcessingMode = 'pref_processing_mode';
  static const _keyTtsEnabled = 'pref_tts_enabled';

  static Future<
      ({
        ThemeMode themeMode,
        String visualPalette,
        ProcessingMode processingMode,
        bool ttsEnabled,
      })> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final themeStr = prefs.getString(_keyThemeMode);
      final paletteStr = prefs.getString(_keyVisualPalette);
      final procStr = prefs.getString(_keyProcessingMode);
      final ttsEnabled = prefs.getBool(_keyTtsEnabled) ?? false;

      final themeMode = themeStr == 'light' ? ThemeMode.light : ThemeMode.dark;
      final visualPalette =
          const {'oled', 'midnight', 'charcoal', 'light'}.contains(paletteStr)
              ? paletteStr!
              : (themeMode == ThemeMode.light ? 'light' : 'oled');

      final processingMode = ProcessingMode.values.firstWhere(
        (m) => m.name == procStr,
        orElse: () => ProcessingMode.hybrid,
      );

      return (
        themeMode: themeMode,
        visualPalette: visualPalette,
        processingMode: processingMode,
        ttsEnabled: ttsEnabled,
      );
    } catch (_) {
      return (
        themeMode: ThemeMode.dark,
        visualPalette: 'oled',
        processingMode: ProcessingMode.hybrid,
        ttsEnabled: false,
      );
    }
  }

  static Future<void> saveTheme(ThemeMode mode, String palette) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyThemeMode, mode == ThemeMode.light ? 'light' : 'dark');
      await prefs.setString(_keyVisualPalette, palette);
    } catch (_) {}
  }

  static Future<void> saveProcessingMode(ProcessingMode mode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyProcessingMode, mode.name);
    } catch (_) {}
  }

  static Future<void> saveTtsEnabled(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyTtsEnabled, enabled);
    } catch (_) {}
  }
}

/// Provider for the currently selected source language
final sourceLanguageProvider =
    StateProvider<SupportedLanguage>((ref) => LanguageConstants.english);

/// Provider for the currently selected target language
final targetLanguageProvider =
    StateProvider<SupportedLanguage>((ref) => LanguageConstants.tamil);

/// Provider for the current audio source (defaults to Media Audio / AudioPlaybackCapture API)
final audioSourceProvider =
    StateProvider<AudioSource>((ref) => AudioSource.systemAudio);

/// Provider for the current caption mode
final captionModeProvider =
    StateProvider<CaptionMode>((ref) => CaptionMode.both);

/// Provider for the subtitle style
final subtitleStyleProvider =
    StateNotifierProvider<SubtitleStyleNotifier, SubtitleStyle>(
  (ref) => SubtitleStyleNotifier(),
);

class SubtitleStyleNotifier extends StateNotifier<SubtitleStyle> {
  SubtitleStyleNotifier() : super(const SubtitleStyle());

  void updateFontSize(double size) =>
      state = state.copyWith(fontSize: size);

  void updateTextColor(dynamic color) =>
      state = state.copyWith(textColor: color);

  void updateBackgroundColor(dynamic color) =>
      state = state.copyWith(backgroundColor: color);

  void updateBackgroundOpacity(double opacity) =>
      state = state.copyWith(backgroundOpacity: opacity);

  void toggleOutline(bool hasOutline) =>
      state = state.copyWith(hasOutline: hasOutline);

  void updateOutlineWidth(double width) =>
      state = state.copyWith(outlineWidth: width);

  void updateWindowWidth(double width) =>
      state = state.copyWith(windowWidth: width);

  void updateBottomOffset(double offset) =>
      state = state.copyWith(bottomOffset: offset);

  void reset() => state = const SubtitleStyle();
}

/// Provider for the current session state
final sessionStateProvider =
    StateProvider<SessionState>((ref) => SessionState.idle);

/// Provider for the processing mode (default Hybrid: offline-first + cloud fallback)
final processingModeProvider =
    StateProvider<ProcessingMode>((ref) => ProcessingMode.hybrid);

/// Provider for the current recognized text (original)
final currentOriginalTextProvider = StateProvider<String>((ref) => '');

/// Provider for the current translated text
final currentTranslatedTextProvider = StateProvider<String>((ref) => '');

/// Provider for the detected source language code
final detectedLanguageProvider = StateProvider<String?>((ref) => null);

/// Provider for whether the overlay is currently visible
final overlayVisibleProvider = StateProvider<bool>((ref) => false);

/// Theme mode provider (dark / light)
final themeModeProvider = StateProvider<ThemeMode>((ref) => ThemeMode.dark);

/// Visual theme palette provider (oled, midnight, charcoal, light)
final visualPaletteProvider = StateProvider<String>((ref) => 'oled');

/// Spoken translated audio output (TTS) toggle provider
final ttsEnabledProvider = StateProvider<bool>((ref) => false);


