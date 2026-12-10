import 'dart:async';
import 'package:flutter/services.dart';
import '../core/constants/app_constants.dart';
import '../models/subtitle_style.dart';

/// Service for managing the floating subtitle overlay (Android)
class OverlayService {
  static const MethodChannel _channel =
      MethodChannel(AppConstants.overlayChannelName);

  final StreamController<void> _closeRequestController =
      StreamController<void>.broadcast();

  final StreamController<String> _modeChangedController =
      StreamController<String>.broadcast();

  final StreamController<bool> _themeModeChangedController =
      StreamController<bool>.broadcast();

  Stream<void> get onCloseRequested => _closeRequestController.stream;
  Stream<String> get onModeChanged => _modeChangedController.stream;
  Stream<bool> get onThemeModeChanged => _themeModeChangedController.stream;

  bool _isVisible = false;
  bool get isVisible => _isVisible;

  OverlayService() {
    _channel.setMethodCallHandler(_handleNativeCall);
  }

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    switch (call.method) {
      case 'onCloseRequested':
        _isVisible = false;
        _closeRequestController.add(null);
        break;
      case 'onModeChanged':
        final mode = (call.arguments as String?) ?? 'both';
        _modeChangedController.add(mode);
        break;
      case 'onThemeModeChanged':
        final isDark = (call.arguments as bool?) ?? true;
        _themeModeChangedController.add(isDark);
        break;
      default:
        break;
    }
  }

  /// Show the floating subtitle overlay
  Future<bool> showOverlay(
    SubtitleStyle style, {
    String initialOriginalText = 'VerbLive Live Captions',
    String initialTranslatedText = 'Listening for audio playback...',
    String displayMode = 'both',
    bool isDarkMode = true,
  }) async {
    try {
      final result = await _channel.invokeMethod<bool>('showOverlay', {
        'fontSize': style.fontSize,
        'textColor': style.textColor.toARGB32(),
        'backgroundColor': style.backgroundColor.toARGB32(),
        'backgroundOpacity': style.backgroundOpacity,
        'hasOutline': style.hasOutline,
        'outlineWidth': style.outlineWidth,
        'windowWidth': style.windowWidth,
        'bottomOffset': style.bottomOffset,
        'textAlign': style.textAlign.name,
        'initialOriginalText': initialOriginalText,
        'initialTranslatedText': initialTranslatedText,
        'displayMode': displayMode,
        'isDarkMode': isDarkMode,
      });
      _isVisible = result ?? false;
      return _isVisible;
    } catch (e) {
      return false;
    }
  }

  /// Toggle dark/light theme on the active floating overlay
  Future<void> setThemeMode(bool isDarkMode) async {
    try {
      await _channel.invokeMethod('setThemeMode', {
        'isDarkMode': isDarkMode,
      });
    } catch (_) {
      // Ignore
    }
  }

  /// Hide the floating subtitle overlay
  Future<void> hideOverlay() async {
    try {
      await _channel.invokeMethod('hideOverlay');
      _isVisible = false;
    } catch (_) {
      // Ignore
    }
  }

  /// Update the displayed subtitle text with optional synchronization timestamps
  Future<void> updateSubtitleText({
    String? originalText,
    String? translatedText,
    required String displayMode, // 'original', 'translation', 'both'
    int? startMs,
    int? endMs,
    int? sequence,
    int? displayDurationMs,
  }) async {
    try {
      await _channel.invokeMethod('updateText', {
        'originalText': originalText ?? '',
        'translatedText': translatedText ?? '',
        'displayMode': displayMode,
        if (startMs != null) 'startMs': startMs,
        if (endMs != null) 'endMs': endMs,
        if (sequence != null) 'sequence': sequence,
        if (displayDurationMs != null) 'displayDurationMs': displayDurationMs,
      });
    } catch (_) {
      // Ignore
    }
  }

  /// Check if the app has permission to draw overlays
  Future<bool> hasOverlayPermission() async {
    try {
      final result = await _channel.invokeMethod<bool>('hasOverlayPermission');
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Request permission to draw overlays
  Future<bool> requestOverlayPermission() async {
    try {
      final result = await _channel
          .invokeMethod<bool>('requestOverlayPermission')
          .timeout(
            const Duration(seconds: 4),
            onTimeout: () => hasOverlayPermission(),
          );
      return result ?? false;
    } catch (_) {
      return await hasOverlayPermission();
    }
  }

  /// Update overlay style without recreating
  Future<void> updateStyle(SubtitleStyle style) async {
    try {
      await _channel.invokeMethod('updateStyle', {
        'fontSize': style.fontSize,
        'textColor': style.textColor.toARGB32(),
        'backgroundColor': style.backgroundColor.toARGB32(),
        'backgroundOpacity': style.backgroundOpacity,
        'hasOutline': style.hasOutline,
        'outlineWidth': style.outlineWidth,
        'windowWidth': style.windowWidth,
        'bottomOffset': style.bottomOffset,
        'textAlign': style.textAlign.name,
      });
    } catch (_) {
      // Ignore
    }
  }

  void dispose() {
    _closeRequestController.close();
    _modeChangedController.close();
    _themeModeChangedController.close();
    if (_isVisible) {
      hideOverlay();
    }
  }
}

