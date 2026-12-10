import 'package:flutter_test/flutter_test.dart';
import 'package:livelingo/models/caption_entry.dart';
import 'package:livelingo/models/caption_session.dart';
import 'package:livelingo/models/enums.dart';

void main() {
  group('CaptionEntry & Session Serialization Tests', () {
    test('CaptionEntry serializes and deserializes accurately', () {
      final now = DateTime.now();
      final entry = CaptionEntry(
        id: 'entry-001',
        originalText: 'こんにちは',
        translatedText: 'வணக்கம்',
        sourceLanguage: 'ja',
        targetLanguage: 'ta',
        timestamp: now,
        confidence: 0.95,
      );

      final json = entry.toJson();
      final recovered = CaptionEntry.fromJson(json);

      expect(recovered.id, equals('entry-001'));
      expect(recovered.originalText, equals('こんにちは'));
      expect(recovered.translatedText, equals('வணக்கம்'));
      expect(recovered.sourceLanguage, equals('ja'));
      expect(recovered.targetLanguage, equals('ta'));
      expect(recovered.confidence, equals(0.95));
    });

    test('CaptionSession duration and status are accurately calculated', () {
      final start = DateTime.now().subtract(const Duration(minutes: 5, seconds: 30));
      final end = DateTime.now();

      final session = CaptionSession(
        id: 'session-001',
        startTime: start,
        endTime: end,
        sourceLanguageCode: 'ja',
        targetLanguageCode: 'ta',
        captionMode: CaptionMode.both,
        audioSource: AudioSource.systemAudio,
        state: SessionState.idle,
      );

      expect(session.duration.inMinutes, equals(5));
      expect(session.duration.inSeconds >= 330, isTrue);
    });
  });
}

