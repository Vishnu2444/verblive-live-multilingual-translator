import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:livelingo/services/speech_recognition_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SpeechRecognitionService Unit Tests', () {
    late SpeechRecognitionService service;

    setUp(() {
      service = SpeechRecognitionService();
    });

    tearDown(() {
      service.dispose();
    });

    test('Initializes with default state', () {
      service.setSourceLanguage('ja');
      service.setVadThreshold(0.02);
      expect(service.transcriptionStream, isNotNull);
      expect(service.vadEnergyStream, isNotNull);
    });

    test('Calculates zero energy for pure silence', () async {
      // 1000 samples of 16-bit silence (0)
      final silentBytes = List<int>.filled(2000, 0);

      expectLater(
        service.vadEnergyStream,
        emits(equals(0.0)),
      );

      service.processAudioChunk(silentBytes);
    });

    test('Calculates positive energy for audio with signal', () async {
      // Create a 16-bit sine wave test chunk
      final byteData = ByteData(2000);
      for (int i = 0; i < 1000; i++) {
        // Amplitude ~ 10000
        byteData.setInt16(i * 2, 10000, Endian.little);
      }
      final audioBytes = byteData.buffer.asUint8List().toList();

      expectLater(
        service.vadEnergyStream,
        emits(greaterThan(0.2)),
      );

      service.processAudioChunk(audioBytes);
    });

    test('Emits transcription result when speech arrives', () async {
      service.setSourceLanguage('en');

      expectLater(
        service.transcriptionStream,
        emits(isA<TranscriptionResult>().having(
          (r) => r.text,
          'text',
          equals('Hello world'),
        )),
      );

      service.emitTranscription(text: 'Hello world', language: 'en');
    });
  });
}

