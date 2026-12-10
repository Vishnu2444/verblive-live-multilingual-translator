import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livelingo/core/constants/app_constants.dart';
import 'package:livelingo/core/providers/app_providers.dart';
import 'package:livelingo/core/theme/app_theme.dart';
import 'package:livelingo/main.dart';
import 'package:livelingo/models/enums.dart';
import 'package:livelingo/models/subtitle_style.dart';
import 'package:livelingo/services/overlay_service.dart';
import 'package:livelingo/services/speech_recognition_service.dart';
import 'package:livelingo/services/subtitle_synchronizer.dart';
import 'package:livelingo/widgets/neu_widgets.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Top Bar Dark/Light Toggle & Audio Playback Default Tests', () {
    testWidgets(
        'HomeScreen top bar has LiquidMorphThemeToggle and switches Light/Dark mode',
        (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: LiveLingoApp(initialRoute: '/'),
        ),
      );
      await tester.pumpAndSettle();

      final toggleFinder = find.byKey(const Key('top_theme_toggle'));
      expect(toggleFinder, findsOneWidget);
      expect(find.byType(LiquidMorphThemeToggle), findsOneWidget);

      // Default is dark OLED palette
      final initialScaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(initialScaffold.backgroundColor,
          equals(AppTheme.oledPalette.background));

      // Tap top toggle to switch to Light mode
      await tester.tap(toggleFinder);
      await tester.pump(const Duration(milliseconds: 180));
      await tester.pumpAndSettle();

      final lightScaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(lightScaffold.backgroundColor,
          equals(AppTheme.lightPalette.background));

      // Tap again to switch back to Dark mode
      await tester.tap(toggleFinder);
      await tester.pumpAndSettle();

      final darkAgain = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(darkAgain.backgroundColor,
          equals(AppTheme.oledPalette.background));
    });

    test('audioSourceProvider defaults to AudioSource.systemAudio (Audio Playback Capture)', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(audioSourceProvider), equals(AudioSource.systemAudio));
    });
  });

  group('Stage 5-8 SubtitleSynchronizer & Overlay Sync Tests', () {
    test('Deduplicates overlapping Whisper/ASR segments using timestamps & boundary words',
        () {
      final sync = SubtitleSynchronizer();

      final seq1 = sync.nextSequence();
      sync.recordFinalCommitted('Hello and welcome to our live', endMs: 3000);
      final packet1 = sync.buildSynchronizedPacket(
        sequence: seq1,
        originalText: 'Hello and welcome to our live',
        translatedText: 'வணக்கம் மற்றும் நல்வரவு',
        sourceLanguage: 'en',
        targetLanguage: 'ta',
        startMs: 0,
        endMs: 3000,
        isFinal: true,
      );
      expect(packet1.formattedTimeRange, equals('00:00-00:03'));
      expect(packet1.displayDurationMs, inInclusiveRange(1500, 6000));

      // Overlapping next 3.0s window starting at 2500ms (0.5s overlap)
      final deduped = sync.deduplicateOverlap(
        'to our live translation demo today',
        startMs: 2500,
        overlapMs: 500,
        isFinal: true,
      );
      expect(deduped, equals('translation demo today'));

      // Exact repeat inside overlap window produces empty string to suppress echo
      sync.recordFinalCommitted('to our live translation demo today', endMs: 5500);
      final dup = sync.deduplicateOverlap(
        'translation demo today',
        startMs: 5200,
        overlapMs: 500,
        isFinal: true,
      );
      expect(dup, isEmpty);

      // Non-overlapping later segment is kept intact
      final later = sync.deduplicateOverlap(
        'Next chapter begins now',
        startMs: 9000,
        overlapMs: 0,
        isFinal: true,
      );
      expect(later, equals('Next chapter begins now'));
    });

    test('Enforces monotonic sequence so stale async updates are discarded', () {
      final sync = SubtitleSynchronizer();
      final s1 = sync.nextSequence();
      final s2 = sync.nextSequence();
      sync.markFinalDispatched(s2);

      // Older sequence cannot overwrite newer dispatched final
      expect(sync.shouldApplyUpdate(s1, isFinal: false), isFalse);
      expect(sync.shouldApplyUpdate(s1, isFinal: true), isFalse);
      expect(sync.shouldApplyUpdate(s2, isFinal: true), isTrue);
    });

    test('SpeechRecognitionService parses timestamps and segments from native channel',
        () async {
      const channel = MethodChannel(AppConstants.speechChannelName);
      final service = SpeechRecognitionService(channel: channel);
      addTearDown(service.dispose);

      TranscriptionResult? received;
      final sub = service.transcriptionStream.listen((r) => received = r);
      addTearDown(sub.cancel);

      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        AppConstants.speechChannelName,
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('onTranscription', {
            'text': 'Welcome back everyone',
            'isFinal': true,
            'language': 'en',
            'startMs': 1250,
            'endMs': 3850,
            'overlapMs': 500,
            'sequence': 7,
            'segments': [
              {
                'text': 'Welcome back everyone',
                'startMs': 1250,
                'endMs': 3850,
              }
            ],
          }),
        ),
        (_) {},
      );

      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(received, isNotNull);
      expect(received!.text, equals('Welcome back everyone'));
      expect(received!.startMs, equals(1250));
      expect(received!.endMs, equals(3850));
      expect(received!.overlapMs, equals(500));
      expect(received!.sequence, equals(7));
      expect(received!.segments.length, equals(1));
      expect(received!.segments.first.startMs, equals(1250));
    });

    test('OverlayService forwards sync metadata and theme mode to native overlay',
        () async {
      const overlayChannel = MethodChannel(AppConstants.overlayChannelName);
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(overlayChannel, (call) async {
        calls.add(call);
        return true;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(overlayChannel, null);
      });

      final overlay = OverlayService();
      addTearDown(overlay.dispose);

      await overlay.showOverlay(const SubtitleStyle(), isDarkMode: false);
      await overlay.updateSubtitleText(
        originalText: 'Test line',
        translatedText: 'சோதனை வரி',
        displayMode: 'both',
        startMs: 1000,
        endMs: 3200,
        sequence: 4,
        displayDurationMs: 2200,
      );
      await overlay.setThemeMode(true);

      final showArgs = calls.firstWhere((c) => c.method == 'showOverlay').arguments as Map;
      expect(showArgs['isDarkMode'], isFalse);

      final updateArgs = calls.firstWhere((c) => c.method == 'updateText').arguments as Map;
      expect(updateArgs['startMs'], equals(1000));
      expect(updateArgs['endMs'], equals(3200));
      expect(updateArgs['sequence'], equals(4));
      expect(updateArgs['displayDurationMs'], equals(2200));

      final themeArgs = calls.firstWhere((c) => c.method == 'setThemeMode').arguments as Map;
      expect(themeArgs['isDarkMode'], isTrue);
    });
  });
}
