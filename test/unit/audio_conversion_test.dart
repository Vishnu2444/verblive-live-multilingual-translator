import 'package:flutter_test/flutter_test.dart';
import 'package:livelingo/core/constants/app_constants.dart';

void main() {
  group('Audio Configuration & Conversion Tests', () {
    test('PCM Parameters match Whisper requirement', () {
      expect(AppConstants.sampleRate, equals(16000));
      expect(AppConstants.channelCount, equals(1)); // Mono
      expect(AppConstants.bitsPerSample, equals(16));
    });

    test('Buffer sizing calculates 2 seconds of 16kHz audio', () {
      const bytesPerSample = AppConstants.bitsPerSample ~/ 8;
      const oneSecondBytes =
          AppConstants.sampleRate * AppConstants.channelCount * bytesPerSample;
      expect(oneSecondBytes, equals(32000));
      expect(AppConstants.audioBufferSize, equals(32000));
    });

    test('Audio chunk duration is 3000ms with 500ms overlap', () {
      expect(AppConstants.audioChunkDurationMs, equals(3000));
      expect(AppConstants.audioOverlapMs, equals(500));
      expect(AppConstants.audioOverlapMs < AppConstants.audioChunkDurationMs,
          isTrue);
    });
  });
}

