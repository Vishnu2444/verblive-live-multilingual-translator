import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../core/constants/app_constants.dart';

/// Native Text-to-Speech service for speaking translated live captions aloud.
class TtsService {
  static final TtsService shared = TtsService();

  static const MethodChannel _ttsChannel =
      MethodChannel(AppConstants.ttsChannelName);

  final StreamController<bool> _speakingController =
      StreamController<bool>.broadcast();

  Stream<bool> get speakingStream => _speakingController.stream;

  bool _isSpeaking = false;
  DateTime _lastSpeechCompletedAt = DateTime.fromMillisecondsSinceEpoch(0);
  String _lastSpokenText = '';

  bool get isSpeaking => _isSpeaking;
  bool get isInEchoCooldown =>
      _isSpeaking ||
      DateTime.now().difference(_lastSpeechCompletedAt).inMilliseconds < 450;

  TtsService({MethodChannel? channel}) {
    final ch = channel ?? _ttsChannel;
    try {
      ch.setMethodCallHandler(_handleNativeCall);
    } catch (_) {
      // Headless unit test environments
    }
  }

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    if (call.method == 'onSpeakingStateChanged') {
      final speaking = (call.arguments as bool?) ?? false;
      _isSpeaking = speaking;
      if (!speaking) {
        _lastSpeechCompletedAt = DateTime.now();
      }
      if (!_speakingController.isClosed) {
        _speakingController.add(speaking);
      }
    }
  }

  Future<bool> speak(
    String text, {
    required String languageCode,
    double rate = 1.05,
  }) async {
    final clean = text.trim();
    if (clean.isEmpty || clean == _lastSpokenText) {
      return false;
    }
    _lastSpokenText = clean;
    try {
      final ok = await _ttsChannel.invokeMethod<bool>('speak', {
        'text': clean,
        'language': languageCode,
        'rate': rate,
      });
      return ok ?? false;
    } catch (e) {
      debugPrint('TTS speak note: $e');
      return false;
    }
  }

  Future<void> stop() async {
    _isSpeaking = false;
    _lastSpokenText = '';
    try {
      await _ttsChannel.invokeMethod('stop');
    } catch (_) {}
  }

  Future<void> setSpeechRate(double rate) async {
    try {
      await _ttsChannel.invokeMethod('setSpeechRate', {'rate': rate});
    } catch (_) {}
  }

  Future<bool> isAvailable() async {
    try {
      return (await _ttsChannel.invokeMethod<bool>('isAvailable')) ?? false;
    } catch (_) {
      return false;
    }
  }

  void dispose() {
    unawaited(stop());
    _speakingController.close();
  }
}
