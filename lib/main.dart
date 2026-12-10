import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/constants/app_constants.dart';
import 'core/theme/app_theme.dart';
import 'screens/home_screen.dart';
import 'screens/customize_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/history_screen.dart';
import 'screens/about_screen.dart';
import 'screens/model_manager_screen.dart';
import 'screens/onboarding_screen.dart';
import 'services/permission_service.dart';

import 'core/providers/app_providers.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Set preferred orientations
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  final savedPrefs = await AppPreferences.load();

  // Set system UI overlay style matching saved theme
  final activePalette = savedPrefs.themeMode == ThemeMode.light
      ? AppTheme.lightPalette
      : AppTheme.resolvePalette(savedPrefs.visualPalette);
  SystemChrome.setSystemUIOverlayStyle(
    SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness:
          activePalette.isLight ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: activePalette.background,
      systemNavigationBarIconBrightness:
          activePalette.isLight ? Brightness.dark : Brightness.light,
    ),
  );

  // Check if user has completed initial onboarding & permissions
  final permissionService = PermissionService();
  final bool hasCompletedOnboarding =
      await permissionService.isOnboardingCompleted();

  runApp(
    ProviderScope(
      overrides: [
        themeModeProvider.overrideWith((ref) => savedPrefs.themeMode),
        visualPaletteProvider.overrideWith((ref) => savedPrefs.visualPalette),
        processingModeProvider.overrideWith((ref) => savedPrefs.processingMode),
        ttsEnabledProvider.overrideWith((ref) => savedPrefs.ttsEnabled),
      ],
      child: LiveLingoApp(
        initialRoute: hasCompletedOnboarding ? '/' : '/onboarding',
      ),
    ),
  );
}

class LiveLingoApp extends ConsumerWidget {
  final String initialRoute;

  const LiveLingoApp({
    super.key,
    this.initialRoute = '/',
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final palette = ref.watch(visualPaletteProvider);
    final activePalette = themeMode == ThemeMode.light
        ? AppTheme.lightPalette
        : AppTheme.resolvePalette(palette);

    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness:
            activePalette.isLight ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: activePalette.background,
        systemNavigationBarIconBrightness:
            activePalette.isLight ? Brightness.dark : Brightness.light,
      ),
    );

    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      themeMode: themeMode,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.getDarkTheme(palette: palette),
      initialRoute: initialRoute,
      routes: {
        '/': (context) => const HomeScreen(),
        '/onboarding': (context) => const OnboardingScreen(),
        '/permissions': (context) =>
            const OnboardingScreen(isFromSettings: true),
        '/customize': (context) => const CustomizeScreen(),
        '/settings': (context) => const SettingsScreen(),
        '/history': (context) => const HistoryScreen(),
        '/about': (context) => const AboutScreen(),
        '/models': (context) => const ModelManagerScreen(),
      },
    );
  }
}
