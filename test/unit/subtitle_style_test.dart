import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livelingo/models/subtitle_style.dart';

void main() {
  group('SubtitleStyle Serialization & Manipulation Tests', () {
    test('Default values match design specifications', () {
      const style = SubtitleStyle();
      expect(style.fontSize, equals(18.0));
      expect(style.textColor, equals(Colors.white));
      expect(style.backgroundColor, equals(Colors.black));
      expect(style.backgroundOpacity, equals(0.7));
      expect(style.hasOutline, isTrue);
      expect(style.windowWidth, equals(0.9));
      expect(style.bottomOffset, equals(100.0));
    });

    test('CopyWith updates individual attributes safely', () {
      const style = SubtitleStyle();
      final updated = style.copyWith(
        fontSize: 24.0,
        backgroundOpacity: 0.9,
        hasOutline: false,
      );
      expect(updated.fontSize, equals(24.0));
      expect(updated.backgroundOpacity, equals(0.9));
      expect(updated.hasOutline, isFalse);
      expect(updated.textColor, equals(style.textColor));
    });

    test('JSON serialization round-trip maintains integrity', () {
      const original = SubtitleStyle(
        fontSize: 22.0,
        textColor: Color(0xFFFDE047),
        backgroundColor: Color(0xFF1E2025),
        backgroundOpacity: 0.85,
        hasOutline: true,
        outlineWidth: 2.0,
        windowWidth: 0.8,
        bottomOffset: 120.0,
      );

      final json = original.toJson();
      final deserialized = SubtitleStyle.fromJson(json);

      expect(deserialized.fontSize, equals(original.fontSize));
      expect(deserialized.backgroundOpacity, equals(original.backgroundOpacity));
      expect(deserialized.hasOutline, equals(original.hasOutline));
      expect(deserialized.outlineWidth, equals(original.outlineWidth));
      expect(deserialized.windowWidth, equals(original.windowWidth));
      expect(deserialized.bottomOffset, equals(original.bottomOffset));
    });
  });
}

