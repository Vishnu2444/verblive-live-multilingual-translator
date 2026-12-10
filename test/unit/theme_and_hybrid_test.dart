import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:livelingo/core/constants/app_constants.dart';
import 'package:livelingo/core/providers/app_providers.dart';
import 'package:livelingo/core/theme/app_theme.dart';
import 'package:livelingo/main.dart';
import 'package:livelingo/models/enums.dart';
import 'package:livelingo/screens/home_screen.dart';
import 'package:livelingo/screens/model_manager_screen.dart';
import 'package:livelingo/screens/settings_screen.dart';
import 'package:livelingo/services/speech_recognition_service.dart';
import 'package:livelingo/services/translation_service.dart';
import 'package:livelingo/services/tts_service.dart';
import 'package:livelingo/widgets/neu_widgets.dart';

class _FakeOnlineEngine implements TranslationEngine {
  int callCount = 0;

  @override
  bool supportsPair(String sourceLanguage, String targetLanguage) =>
      sourceLanguage != targetLanguage;

  @override
  Future<String> translate({
    required String text,
    required String sourceLanguage,
    required String targetLanguage,
  }) async {
    callCount++;
    if (targetLanguage == 'ta') {
      return 'வானிலை மிகவும் நன்றாக உள்ளது';
    }
    return 'cloud:$text';
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Visual Theme Palettes & Propagation Tests', () {
    test('All 4 palettes expose distinct background, card, and recessed colors',
        () {
      final oled = AppTheme.getDarkTheme(palette: 'oled');
      final midnight = AppTheme.getDarkTheme(palette: 'midnight');
      final charcoal = AppTheme.getDarkTheme(palette: 'charcoal');
      final light = AppTheme.lightTheme;

      expect(oled.scaffoldBackgroundColor, equals(AppTheme.oledPalette.background));
      expect(midnight.scaffoldBackgroundColor,
          equals(AppTheme.midnightPalette.background));
      expect(charcoal.scaffoldBackgroundColor,
          equals(AppTheme.charcoalPalette.background));
      expect(light.scaffoldBackgroundColor,
          equals(AppTheme.lightPalette.background));

      final backgrounds = {
        oled.scaffoldBackgroundColor,
        midnight.scaffoldBackgroundColor,
        charcoal.scaffoldBackgroundColor,
        light.scaffoldBackgroundColor,
      };
      expect(backgrounds.length, equals(4));

      final surfaces = {
        oled.extension<VerbLivePaletteColors>()!.surfaceContainer,
        midnight.extension<VerbLivePaletteColors>()!.surfaceContainer,
        charcoal.extension<VerbLivePaletteColors>()!.surfaceContainer,
        light.extension<VerbLivePaletteColors>()!.surfaceContainer,
      };
      expect(surfaces.length, equals(4));
    });

    testWidgets(
        'Selecting Midnight Navy or Light Neumorphic updates NeuCard & Scaffold theme immediately',
        (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: LiveLingoApp(initialRoute: '/settings'),
        ),
      );
      await tester.pumpAndSettle();

      // Default OLED dark scaffold
      final oledScaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(oledScaffold.backgroundColor, equals(AppTheme.oledPalette.background));

      // Open Visual Appearance modal & switch to Midnight Navy
      await tester.tap(find.text('Visual Appearance'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Midnight Navy'));
      await tester.pumpAndSettle();

      final midnightScaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(midnightScaffold.backgroundColor,
          equals(AppTheme.midnightPalette.background));

      // Switch to Light Neumorphic via Dark Mode toggle / Visual Appearance modal
      await tester.tap(find.text('Visual Appearance'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Light Neumorphic'));
      await tester.pumpAndSettle();

      final lightScaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(
          lightScaffold.backgroundColor, equals(AppTheme.lightPalette.background));

      // Verify NeuCard picked up light container surface
      final cardMaterial = tester.widget<Material>(
        find.descendant(
          of: find.byType(NeuCard).first,
          matching: find.byType(Material),
        ).first,
      );
      expect(cardMaterial.color, equals(AppTheme.lightPalette.surfaceContainer));
    });

    test('AppPreferences persists and reloads theme and processing mode',
        () async {
      SharedPreferences.setMockInitialValues({});
      await AppPreferences.saveTheme(ThemeMode.dark, 'midnight');
      await AppPreferences.saveProcessingMode(ProcessingMode.local);

      final loaded = await AppPreferences.load();
      expect(loaded.themeMode, equals(ThemeMode.dark));
      expect(loaded.visualPalette, equals('midnight'));
      expect(loaded.processingMode, equals(ProcessingMode.local));
    });
  });

  group('Hybrid vs Local AI Processing Mode Tests', () {
    test('Local mode strictly skips online translation engines', () async {
      final online = _FakeOnlineEngine();
      final service = TranslationService(
        engines: [online, LocalNeuralTranslationEngine()],
      );

      // Known offline phrase translates locally
      final greeting = await service.translateText(
        text: 'hello',
        sourceLanguage: 'en',
        targetLanguage: 'ta',
        mode: ProcessingMode.local,
      );
      expect(greeting, contains('வணக்கம்'));
      expect(online.callCount, equals(0));

      // Unknown multi-word sentence does NOT hit online engine in Local mode
      final unknown = await service.translateText(
        text: 'The spacecraft orbits Saturn quietly tonight.',
        sourceLanguage: 'en',
        targetLanguage: 'ta',
        mode: ProcessingMode.local,
      );
      expect(online.callCount, equals(0));
      expect(unknown, isNotEmpty);
    });

    test('Hybrid mode uses local first and falls back to cloud for full sentences',
        () async {
      final online = _FakeOnlineEngine();
      final service = TranslationService(
        engines: [online, LocalNeuralTranslationEngine()],
      );

      // Known offline greeting runs in ~0ms without consuming online quota
      final greeting = await service.translateText(
        text: 'thank you',
        sourceLanguage: 'en',
        targetLanguage: 'ta',
        mode: ProcessingMode.hybrid,
      );
      expect(greeting, contains('நன்றி'));
      expect(online.callCount, equals(0));

      // Unknown full sentence invokes cloud fallback
      final sentence = await service.translateText(
        text: 'The spacecraft orbits Saturn quietly tonight.',
        sourceLanguage: 'en',
        targetLanguage: 'ta',
        mode: ProcessingMode.hybrid,
      );
      expect(online.callCount, equals(1));
      expect(sentence, equals('வானிலை மிகவும் நன்றாக உள்ளது'));
    });

    test('SpeechRecognitionService propagates processingMode to native channel',
        () async {
      const channel = MethodChannel(AppConstants.speechChannelName);
      final calls = <MethodCall>[];

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return true;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final speech = SpeechRecognitionService();
      await speech.setProcessingMode('local');
      await speech.startListening('en', mode: 'mic', processingMode: 'local');

      expect(calls.any((c) => c.method == 'setProcessingMode' &&
          (c.arguments as Map)['processingMode'] == 'local'), isTrue);
      expect(calls.any((c) => c.method == 'startListening' &&
          (c.arguments as Map)['processingMode'] == 'local'), isTrue);
    });

    testWidgets('SettingsScreen HUD switches dynamically between Hybrid and Local',
        (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: SettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Default is Hybrid
      expect(find.text('Hybrid AI Mode Active'), findsOneWidget);
      expect(find.text('Local + Cloud'), findsOneWidget);

      // Tap Local On-Device Only
      await tester.tap(find.text('Local On-Device Only'));
      await tester.pumpAndSettle();

      expect(find.text('Local Processing Active'), findsOneWidget);
      expect(find.text('Zero Cloud Leak'), findsOneWidget);
    });
  });

  group('AI Model Download Error & Success Handling Tests', () {
    test('ModelPackagesNotifier surfaces native download error and resets cleanly',
        () async {
      const channel = MethodChannel(AppConstants.speechChannelName);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getDownloadedModels') {
          return <String>['moonshine_tiny_en'];
        }
        if (call.method == 'installSherpaModel') {
          // Simulate native onModelDownloadProgress error callback
          await TestDefaultBinaryMessengerBinding
              .instance.defaultBinaryMessenger
              .handlePlatformMessage(
            AppConstants.speechChannelName,
            const StandardMethodCodec().encodeMethodCall(
              const MethodCall('onModelDownloadProgress', {
                'modelId': 'moonshine_base_en',
                'progress': 0.0,
                'error': 'Download timed out. Check network stability and retry.',
              }),
            ),
            (_) {},
          );
          return false;
        }
        return true;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(modelPackagesProvider.notifier);

      final err = await notifier.startDownload('moonshine_base_en');
      expect(err, contains('timed out'));

      final moonshine = container
          .read(modelPackagesProvider)
          .firstWhere((m) => m.id == 'moonshine_base_en');
      expect(moonshine.isDownloading, isFalse);
      expect(moonshine.isDownloaded, isFalse);
      expect(moonshine.progress, equals(0.0));
      expect(moonshine.errorMessage, contains('timed out'));
    });

    test('ModelPackagesNotifier marks downloaded on success and clears error',
        () async {
      const channel = MethodChannel(AppConstants.speechChannelName);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getDownloadedModels') {
          return <String>['moonshine_tiny_en'];
        }
        if (call.method == 'installSherpaModel') {
          return true;
        }
        return true;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(modelPackagesProvider.notifier);

      final err = await notifier.startDownload('moonshine_tiny_ja');
      expect(err, isNull);

      final jaModel = container
          .read(modelPackagesProvider)
          .firstWhere((m) => m.id == 'moonshine_tiny_ja');
      expect(jaModel.isDownloaded, isTrue);
      expect(jaModel.isDownloading, isFalse);
      expect(jaModel.progress, equals(1.0));
      expect(jaModel.errorMessage, isNull);
    });

    test('Trending high-accuracy models and compact built-in Moonshine Tiny EN are registered', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final packages = container.read(modelPackagesProvider);
      final moonshineBuiltIn = packages.firstWhere((m) => m.id == 'moonshine_tiny_en');
      expect(moonshineBuiltIn.isBuiltIn, isTrue);
      expect(moonshineBuiltIn.isDownloaded, isTrue);

      final ids = packages.map((m) => m.id).toSet();
      expect(ids.contains('parakeet_110m_en'), isTrue);
      expect(ids.contains('parakeet_06b_v3'), isTrue);
      expect(ids.contains('parakeet_06b_en'), isTrue);
      expect(ids.contains('sense_voice_multi'), isTrue);
      expect(ids.contains('whisper_small_multi'), isTrue);
      expect(ids.contains('moonshine_base_ja'), isTrue);
      expect(ids.contains('whisper_base_multi'), isTrue);
    });
  });

  group('Smooth Liquid Morph Toggle Tests', () {
    testWidgets(
        'HomeScreen uses LiquidMorphSegmentedControl and LiquidMorphSwitch smoothly',
        (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LiquidMorphSegmentedControl<AudioSource>),
          findsOneWidget);
      expect(find.byType(LiquidMorphSegmentedControl<CaptionMode>),
          findsOneWidget);
      expect(find.byType(LiquidMorphSwitch), findsOneWidget);

      // Tap Microphone & Media Audio across mid-animation to confirm liquid morph transition runs smoothly
      await tester.tap(find.text('Microphone'));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Media Audio'));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();

      // Toggle TTS LiquidMorphSwitch
      await tester.tap(find.byType(LiquidMorphSwitch));
      await tester.pump(const Duration(milliseconds: 140));
      await tester.pumpAndSettle();
      expect(find.text('Speaking translated captions aloud'), findsOneWidget);
    });
  });

  group('Text-to-Speech (TTS) Service & Controls Tests', () {
    test('TtsService invokes native channel, deduplicates repeats, and tracks echo state',
        () async {
      const channel = MethodChannel(AppConstants.ttsChannelName);
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return true;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final tts = TtsService(channel: channel);
      await tts.speak('வணக்கம்', languageCode: 'ta');
      // Identical repeat is deduplicated while same utterance is active
      final duplicateResult = await tts.speak('வணக்கம்', languageCode: 'ta');
      expect(duplicateResult, isFalse);

      // Simulate native speaking callback true -> false
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        AppConstants.ttsChannelName,
        const StandardMethodCodec()
            .encodeMethodCall(const MethodCall('onSpeakingStateChanged', true)),
        (_) {},
      );
      expect(tts.isSpeaking, isTrue);
      expect(tts.isInEchoCooldown, isTrue);

      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        AppConstants.ttsChannelName,
        const StandardMethodCodec()
            .encodeMethodCall(const MethodCall('onSpeakingStateChanged', false)),
        (_) {},
      );
      expect(tts.isSpeaking, isFalse);
      await tts.stop();
      expect(calls.where((c) => c.method == 'speak').length, equals(1));
      expect(calls.any((c) => c.method == 'stop'), isTrue);
    });

    test('AppPreferences persists and reloads TTS enabled state', () async {
      SharedPreferences.setMockInitialValues({});
      await AppPreferences.saveTtsEnabled(true);
      final loaded = await AppPreferences.load();
      expect(loaded.ttsEnabled, isTrue);
    });
  });
}
