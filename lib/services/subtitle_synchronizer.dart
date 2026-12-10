/// Stage 7: Real-time subtitle synchronizer for overlapping speech segments.
///
/// Aligns recognized segments with capture-timeline timestamps, removes repeated
/// overlap-tail words across adjacent Whisper/ASR windows, enforces monotonic
/// async translation ordering, and computes synchronized overlay display timing.
class SynchronizedSubtitle {
  final int sequence;
  final String originalText;
  final String translatedText;
  final String sourceLanguage;
  final String targetLanguage;
  final int startMs;
  final int endMs;
  final int displayDurationMs;
  final bool isFinal;

  const SynchronizedSubtitle({
    required this.sequence,
    required this.originalText,
    required this.translatedText,
    required this.sourceLanguage,
    required this.targetLanguage,
    required this.startMs,
    required this.endMs,
    required this.displayDurationMs,
    this.isFinal = true,
  });

  String get formattedTimeRange {
    String fmt(int ms) {
      final secs = (ms ~/ 1000).clamp(0, 359999);
      final m = (secs ~/ 60).toString().padLeft(2, '0');
      final s = (secs % 60).toString().padLeft(2, '0');
      return '$m:$s';
    }

    if (endMs > startMs) {
      return '${fmt(startMs)}-${fmt(endMs)}';
    }
    return fmt(startMs);
  }
}

class SubtitleSynchronizer {
  int _sequence = 0;
  int _latestFinalSeq = 0;
  int _latestAppliedSeq = 0;
  int _lastFinalEndMs = -1;
  String _lastFinalText = '';

  int get currentSequence => _sequence;
  int get latestFinalSeq => _latestFinalSeq;
  int get latestAppliedSeq => _latestAppliedSeq;

  int nextSequence() => ++_sequence;

  /// Reset synchronizer state cleanly at session or source-language boundary.
  void reset() {
    _sequence = 0;
    _latestFinalSeq = 0;
    _latestAppliedSeq = 0;
    _lastFinalEndMs = -1;
    _lastFinalText = '';
  }

  /// Compute smooth reading hold time in milliseconds based on audio duration and length.
  int computeDisplayDurationMs(
    String text, {
    int? startMs,
    int? endMs,
  }) {
    final audioSpanMs = (startMs != null && endMs != null && endMs > startMs)
        ? (endMs - startMs)
        : 0;
    final readingMs = text.trim().length * 55;
    final raw = audioSpanMs > readingMs ? audioSpanMs : readingMs;
    return raw.clamp(1500, 6000);
  }

  static String _normalizeToken(String token) {
    return token
        .toLowerCase()
        .replaceAll(RegExp(r'^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$', unicode: true), '');
  }

  /// Removes duplicated words/characters at segment boundary when adjacent audio
  /// segments overlap in time (e.g. 0.5s tail overlap between Whisper windows).
  String deduplicateOverlap(
    String incomingText, {
    int? startMs,
    int overlapMs = 0,
    bool isFinal = true,
  }) {
    final cleaned = incomingText.trim();
    if (cleaned.isEmpty) return '';
    if (_lastFinalText.isEmpty) return cleaned;

    final hasTemporalOverlap = overlapMs > 0 ||
        (startMs != null && _lastFinalEndMs >= 0 && startMs <= _lastFinalEndMs + 220);
    if (!hasTemporalOverlap) return cleaned;

    // Exact or near-duplicate repeat across overlap boundary
    final prevNorm = _normalizeToken(_lastFinalText);
    final currNorm = _normalizeToken(cleaned);
    if (currNorm.isNotEmpty && currNorm == prevNorm) {
      return '';
    }

    final prevWords = _lastFinalText.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final currWords = cleaned.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();

    if (prevWords.length >= 2 && currWords.length >= 2) {
      final maxOverlap =
          (prevWords.length < currWords.length ? prevWords.length : currWords.length)
              .clamp(0, 8);
      int bestK = 0;
      for (int k = maxOverlap; k >= 1; k--) {
        bool matches = true;
        for (int i = 0; i < k; i++) {
          final a = _normalizeToken(prevWords[prevWords.length - k + i]);
          final b = _normalizeToken(currWords[i]);
          if (a.isEmpty || a != b) {
            matches = false;
            break;
          }
        }
        if (matches) {
          bestK = k;
          break;
        }
      }

      if (bestK > 0) {
        if (bestK >= currWords.length) {
          return isFinal ? '' : cleaned;
        }
        return currWords.sublist(bestK).join(' ');
      }
    }

    // Character suffix-prefix fallback for unspaced scripts (Japanese / Chinese / etc.)
    if (!cleaned.contains(' ') && cleaned.length >= 3 && _lastFinalText.length >= 3) {
      final maxChars =
          (_lastFinalText.length < cleaned.length ? _lastFinalText.length : cleaned.length)
              .clamp(0, 12);
      for (int k = maxChars; k >= 2; k--) {
        if (_lastFinalText.endsWith(cleaned.substring(0, k))) {
          final rem = cleaned.substring(k).trim();
          if (rem.isEmpty) return isFinal ? '' : cleaned;
          return rem;
        }
      }
    }

    return cleaned;
  }

  /// Registers a sequence as final before awaiting async translation.
  void markFinalDispatched(int seq) {
    if (seq > _latestFinalSeq) {
      _latestFinalSeq = seq;
    }
  }

  /// Validates whether an async result should still be rendered onto the floating window.
  bool shouldApplyUpdate(int seq, {required bool isFinal}) {
    if (isFinal) {
      if (seq < _latestFinalSeq) return false;
      _latestFinalSeq = seq;
      _latestAppliedSeq = seq;
      return true;
    }
    if (seq < _latestFinalSeq || seq < _latestAppliedSeq) {
      return false;
    }
    _latestAppliedSeq = seq;
    return true;
  }

  void recordFinalCommitted(String rawOriginalText, {int? endMs}) {
    final cleaned = rawOriginalText.trim();
    if (cleaned.isNotEmpty) {
      _lastFinalText = cleaned;
    }
    if (endMs != null && endMs > _lastFinalEndMs) {
      _lastFinalEndMs = endMs;
    }
  }

  SynchronizedSubtitle buildSynchronizedPacket({
    required int sequence,
    required String originalText,
    required String translatedText,
    required String sourceLanguage,
    required String targetLanguage,
    int? startMs,
    int? endMs,
    required bool isFinal,
  }) {
    final safeStart = (startMs ?? (_lastFinalEndMs > 0 ? _lastFinalEndMs : 0))
        .clamp(0, 1 << 30);
    final safeEnd = (endMs != null && endMs >= safeStart)
        ? endMs
        : safeStart + 1500;
    final holdMs = computeDisplayDurationMs(
      translatedText.isNotEmpty ? translatedText : originalText,
      startMs: safeStart,
      endMs: safeEnd,
    );
    return SynchronizedSubtitle(
      sequence: sequence,
      originalText: originalText,
      translatedText: translatedText,
      sourceLanguage: sourceLanguage,
      targetLanguage: targetLanguage,
      startMs: safeStart,
      endMs: safeEnd,
      displayDurationMs: holdMs,
      isFinal: isFinal,
    );
  }
}
