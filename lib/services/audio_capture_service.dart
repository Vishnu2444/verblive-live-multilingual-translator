import 'dart:async';
import 'package:flutter/services.dart';
import '../core/constants/app_constants.dart';

/// Service for communicating with native Android audio capture
class AudioCaptureService {
  static const MethodChannel _channel =
      MethodChannel(AppConstants.audioChannelName);

  final StreamController<List<int>> _audioStreamController =
      StreamController<List<int>>.broadcast();

  final StreamController<String> _statusController =
      StreamController<String>.broadcast();

  bool _isCapturing = false;

  /// Stream of raw audio data chunks (PCM 16-bit, 16kHz, mono)
  Stream<List<int>> get audioStream => _audioStreamController.stream;

  /// Stream of status updates from native layer
  Stream<String> get statusStream => _statusController.stream;

  bool get isCapturing => _isCapturing;

  AudioCaptureService() {
    _channel.setMethodCallHandler(_handleNativeCall);
  }

  /// Start capturing system audio (requires MediaProjection permission)
  Future<bool> startSystemAudioCapture() async {
    try {
      final result = await _channel.invokeMethod<bool>('startSystemCapture');
      _isCapturing = result ?? false;
      if (_isCapturing) {
        _statusController.add('capturing');
      }
      return _isCapturing;
    } on PlatformException catch (e) {
      _isCapturing = false;
      _statusController.add('error:${e.message}');
      return false;
    } catch (e) {
      _isCapturing = false;
      _statusController.add('error:$e');
      return false;
    }
  }

  /// Start capturing from microphone
  Future<bool> startMicrophoneCapture() async {
    try {
      final result = await _channel.invokeMethod<bool>('startMicCapture');
      _isCapturing = result ?? false;
      if (_isCapturing) {
        _statusController.add('capturing');
      }
      return _isCapturing;
    } on PlatformException catch (e) {
      _isCapturing = false;
      _statusController.add('error:${e.message}');
      return false;
    } catch (e) {
      _isCapturing = false;
      _statusController.add('error:$e');
      return false;
    }
  }

  /// Stop audio capture
  Future<void> stopCapture() async {
    try {
      await _channel.invokeMethod('stopCapture');
      _isCapturing = false;
      _statusController.add('stopped');
    } on PlatformException catch (e) {
      _statusController.add('error:${e.message}');
    }
  }

  /// Request MediaProjection permission (Android)
  Future<bool> requestMediaProjectionPermission() async {
    try {
      final result =
          await _channel.invokeMethod<bool>('requestMediaProjection');
      return result ?? false;
    } on PlatformException {
      return false;
    }
  }

  /// Check if overlay permission is granted
  Future<bool> hasOverlayPermission() async {
    try {
      final result =
          await _channel.invokeMethod<bool>('hasOverlayPermission');
      return result ?? false;
    } on PlatformException {
      return false;
    }
  }

  /// Request overlay (SYSTEM_ALERT_WINDOW) permission
  Future<bool> requestOverlayPermission() async {
    try {
      final result =
          await _channel.invokeMethod<bool>('requestOverlayPermission');
      return result ?? false;
    } on PlatformException {
      return false;
    }
  }

  /// Handle calls from native code
  Future<dynamic> _handleNativeCall(MethodCall call) async {
    switch (call.method) {
      case 'onAudioData':
        final data = call.arguments as Uint8List;
        _audioStreamController.add(data.toList());
        break;
      case 'onStatusChange':
        final status = call.arguments as String;
        _statusController.add(status);
        if (status == 'stopped' || status.startsWith('error')) {
          _isCapturing = false;
        }
        break;
      case 'onError':
        final error = call.arguments as String;
        _statusController.add('error:$error');
        _isCapturing = false;
        break;
    }
  }

  void dispose() {
    _audioStreamController.close();
    _statusController.close();
  }
}

