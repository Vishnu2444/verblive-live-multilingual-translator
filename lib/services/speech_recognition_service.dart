import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../core/constants/app_constants.dart';

class TimedTranscriptSegment {
  final String text;
  final int startMs;
  final int endMs;

  const TimedTranscriptSegment({
    required this.text,
    required this.startMs,
    required this.endMs,
  });
}

class TranscriptionResult {
  final String text;
  final String language;
  final double confidence;
  final DateTime timestamp;
  final bool isFinal;
  final int? startMs;
  final int? endMs;
  final int overlapMs;
  final int? sequence;
  final List<TimedTranscriptSegment> segments;

  const TranscriptionResult({
    required this.text,
    required this.language,
    required this.confidence,
    required this.timestamp,
    this.isFinal = true,
    this.startMs,
    this.endMs,
    this.overlapMs = 0,
    this.sequence,
    this.segments = const [],
  });
}

/// Service managing native Android SpeechRecognizer, audio buffer,
/// Voice Activity Detection, and live continuous speech transcription.
class SpeechRecognitionService {
  static final SpeechRecognitionService shared = SpeechRecognitionService();

  static const MethodChannel _speechChannel =
      MethodChannel(AppConstants.speechChannelName);

  final StreamController<TranscriptionResult> _transcriptionController =
      StreamController<TranscriptionResult>.broadcast();

  final StreamController<double> _vadEnergyController =
      StreamController<double>.broadcast();

  final StreamController<Map<String, dynamic>> _modelStatusController =
      StreamController<Map<String, dynamic>>.broadcast();

  final StreamController<Map<String, dynamic>> _downloadProgressController =
      StreamController<Map<String, dynamic>>.broadcast();

  Stream<TranscriptionResult> get transcriptionStream =>
      _transcriptionController.stream;

  Stream<double> get vadEnergyStream => _vadEnergyController.stream;

  Stream<Map<String, dynamic>> get modelStatusStream =>
      _modelStatusController.stream;

  Stream<Map<String, dynamic>> get downloadProgressStream =>
      _downloadProgressController.stream;

  final List<int> _audioBuffer = [];
  String _lastTranscribedText = '';

  double _vadThreshold = 0.012;
  double get vadThreshold => _vadThreshold;
  String _activeSourceLanguage = 'auto';
  String _activeProcessingMode = 'hybrid';
  bool _isListening = false;

  bool get isListening => _isListening;
  String get activeProcessingMode => _activeProcessingMode;

  SpeechRecognitionService({MethodChannel? channel}) {
    final ch = channel ?? _speechChannel;
    try {
      ch.setMethodCallHandler(_handleNativeCall);
    } catch (_) {
      // In isolated test environments where binding is uninitialized
    }
  }

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    switch (call.method) {
      case 'onTranscription':
        final map = call.arguments as Map<dynamic, dynamic>;
        final text = (map['text'] as String?)?.trim() ?? '';
        final isFinal = (map['isFinal'] as bool?) ?? true;
        final language = (map['language'] as String?) ?? _activeSourceLanguage;
        final startMs = (map['startMs'] as num?)?.toInt();
        final endMs = (map['endMs'] as num?)?.toInt();
        final overlapMs = (map['overlapMs'] as num?)?.toInt() ?? 0;
        final sequence = (map['sequence'] as num?)?.toInt();
        final rawSegs = map['segments'] as List<dynamic>?;
        final parsedSegs = <TimedTranscriptSegment>[
          if (rawSegs != null)
            for (final item in rawSegs)
              if (item is Map)
                TimedTranscriptSegment(
                  text: (item['text'] as String?) ?? text,
                  startMs: (item['startMs'] as num?)?.toInt() ?? (startMs ?? 0),
                  endMs: (item['endMs'] as num?)?.toInt() ?? (endMs ?? (startMs ?? 0)),
                ),
        ];

        if (text.isNotEmpty) {
          // Avoid spamming identical partial results, but always accept final results
          if (!isFinal && text == _lastTranscribedText) {
            return;
          }
          _lastTranscribedText = text;
          emitTranscription(
            text: text,
            language: language,
            isFinal: isFinal,
            startMs: startMs,
            endMs: endMs,
            overlapMs: overlapMs,
            sequence: sequence,
            segments: parsedSegs,
          );
        }
        break;
      case 'onRmsChanged':
        final rms = (call.arguments as num?)?.toDouble() ?? 0.0;
        final normalized = rms.clamp(0.0, 1.0);
        _vadEnergyController.add(normalized);
        break;
      case 'onModelStatus':
        if (call.arguments is Map) {
          _modelStatusController.add(Map<String, dynamic>.from(call.arguments as Map));
        }
        break;
      case 'onModelDownloadProgress':
        if (call.arguments is Map) {
          _downloadProgressController.add(Map<String, dynamic>.from(call.arguments as Map));
        }
        break;
      default:
        break;
    }
  }

  void setSourceLanguage(String languageCode) {
    _activeSourceLanguage = languageCode == 'auto' ? 'auto' : languageCode;
    if (_isListening) {
      unawaited(_notifyNativeSourceLanguage(languageCode));
    }
  }

  Future<void> setProcessingMode(String processingMode) async {
    _activeProcessingMode = processingMode;
    try {
      await _speechChannel.invokeMethod('setProcessingMode', {
        'processingMode': processingMode,
      });
    } catch (_) {
      // Ignore in test environments
    }
  }

  Future<void> _notifyNativeSourceLanguage(String languageCode) async {
    try {
      await _speechChannel.invokeMethod('setSourceLanguage', {
        'language': languageCode,
      });
    } catch (_) {
      // Ignore in test environments
    }
  }

  void setVadThreshold(double threshold) {
    _vadThreshold = threshold;
  }

  /// Check if an on-device offline model (e.g. Vosk) is loaded in native layer
  Future<bool> isModelLoaded() async {
    try {
      final loaded = await _speechChannel.invokeMethod<bool>('isModelLoaded');
      return loaded ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Load an offline AI model from the given directory path
  Future<bool> loadModel(String modelPath) async {
    try {
      final success = await _speechChannel.invokeMethod<bool>('loadModel', {
        'modelPath': modelPath,
      });
      return success ?? false;
    } catch (e) {
      debugPrint('Error loading on-device model: $e');
      return false;
    }
  }

  /// Query installed on-device Sherpa-ONNX model IDs
  Future<List<String>> getDownloadedModels() async {
    try {
      final list = await _speechChannel.invokeMethod<List<dynamic>>('getDownloadedModels');
      return list?.map((e) => e.toString()).toList() ?? ['moonshine_tiny_en'];
    } catch (_) {
      return ['moonshine_tiny_en'];
    }
  }

  /// Download & install a Sherpa-ONNX language model via native extractor
  Future<bool> installSherpaModel(String modelId, {String? url}) async {
    try {
      final success = await _speechChannel.invokeMethod<bool>('installSherpaModel', {
        'modelId': modelId,
        if (url != null) 'url': url,
      });
      return success ?? false;
    } catch (e) {
      debugPrint('Error installing Sherpa model $modelId: $e');
      return false;
    }
  }

  /// Delete an optional downloaded Sherpa-ONNX language model
  Future<bool> deleteSherpaModel(String modelId) async {
    try {
      final success = await _speechChannel.invokeMethod<bool>('deleteSherpaModel', {
        'modelId': modelId,
      });
      return success ?? false;
    } catch (e) {
      debugPrint('Error deleting Sherpa model $modelId: $e');
      return false;
    }
  }

  /// Install and load an on-device offline model from a downloaded zip archive
  Future<bool> installModelFromZip(String zipPath) async {
    try {
      final success =
          await _speechChannel.invokeMethod<bool>('installModelFromZip', {
        'zipPath': zipPath,
      });
      return success ?? false;
    } catch (e) {
      debugPrint('Error installing model from zip: $e');
      return false;
    }
  }

  /// Start live continuous speech recognition on native Android
  Future<bool> startListening(
    String languageCode, {
    String mode = 'mic',
    String? processingMode,
  }) async {
    _activeSourceLanguage = languageCode;
    if (processingMode != null && processingMode.isNotEmpty) {
      _activeProcessingMode = processingMode;
    }
    _isListening = true;
    _lastTranscribedText = '';

    try {
      final success = await _speechChannel.invokeMethod<bool>('startListening', {
        'language': languageCode,
        'mode': mode,
        'processingMode': _activeProcessingMode,
      });
      return success ?? true;
    } catch (e) {
      debugPrint('Native speech recognition start exception: $e');
      return false;
    }
  }

  /// Stop live speech recognition
  Future<void> stopListening() async {
    _isListening = false;
    _lastTranscribedText = '';

    try {
      await _speechChannel.invokeMethod('stopListening');
    } catch (e) {
      debugPrint('Native speech recognition stop exception: $e');
    }
  }

  /// Process an incoming PCM 16-bit 16kHz mono audio chunk for RMS energy / VAD
  void processAudioChunk(List<int> chunk) {
    if (chunk.isEmpty) return;

    _audioBuffer.addAll(chunk);

    // Compute RMS Energy for visualizer HUD
    final energy = _calculateRmsEnergy(chunk);
    _vadEnergyController.add(energy);

    // Keep buffer manageable
    if (_audioBuffer.length > 32000) {
      _audioBuffer.clear();
    }
  }

  /// Calculate Root-Mean-Square (RMS) energy from 16-bit signed PCM samples
  double _calculateRmsEnergy(List<int> bytes) {
    if (bytes.length < 2) return 0.0;

    final sampleCount = bytes.length ~/ 2;
    double sumSquares = 0.0;

    final byteData = ByteData.sublistView(Uint8List.fromList(bytes));

    for (int i = 0; i < sampleCount; i++) {
      final sample = byteData.getInt16(i * 2, Endian.little);
      final normalized = sample / 32768.0;
      sumSquares += normalized * normalized;
    }

    return sqrt(sumSquares / sampleCount);
  }

  /// Explicitly emit a transcription result
  void emitTranscription({
    required String text,
    required String language,
    bool isFinal = true,
    double confidence = 0.95,
    int? startMs,
    int? endMs,
    int overlapMs = 0,
    int? sequence,
    List<TimedTranscriptSegment> segments = const [],
  }) {
    if (text.trim().isEmpty) return;
    _transcriptionController.add(TranscriptionResult(
      text: text.trim(),
      language: language,
      confidence: confidence,
      timestamp: DateTime.now(),
      isFinal: isFinal,
      startMs: startMs,
      endMs: endMs,
      overlapMs: overlapMs,
      sequence: sequence,
      segments: segments,
    ));
  }

  void reset() {
    _audioBuffer.clear();
    _lastTranscribedText = '';
    _isListening = false;
  }

  void dispose() {
    stopListening();
    _transcriptionController.close();
    _vadEnergyController.close();
    _modelStatusController.close();
    _downloadProgressController.close();
    _audioBuffer.clear();
  }
}
