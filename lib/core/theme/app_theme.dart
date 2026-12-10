import 'package:flutter/material.dart';

/// Dynamic theme palette extension propagated via [ThemeData.extensions].
@immutable
class VerbLivePaletteColors extends ThemeExtension<VerbLivePaletteColors> {
  final bool isLight;
  final Color background;
  final Color surface;
  final Color surfaceLow;
  final Color surfaceContainer;
  final Color surfaceBright;
  final Color surfaceLowest;
  final Color onSurface;
  final Color onSurfaceVariant;
  final Color textMuted;
  final Color outline;
  final Color border;
  final Color shadowLight;
  final Color shadowDark;

  const VerbLivePaletteColors({
    required this.isLight,
    required this.background,
    required this.surface,
    required this.surfaceLow,
    required this.surfaceContainer,
    required this.surfaceBright,
    required this.surfaceLowest,
    required this.onSurface,
    required this.onSurfaceVariant,
    required this.textMuted,
    required this.outline,
    required this.border,
    required this.shadowLight,
    required this.shadowDark,
  });

  List<BoxShadow> get convexShadow => [
        BoxShadow(
          color: shadowLight,
          offset: const Offset(-3, -3),
          blurRadius: 8,
        ),
        BoxShadow(
          color: shadowDark,
          offset: isLight ? const Offset(4, 4) : const Offset(5, 5),
          blurRadius: isLight ? 10 : 14,
        ),
      ];

  List<BoxShadow> get convexSmShadow => [
        BoxShadow(
          color: shadowLight,
          offset: const Offset(-2, -2),
          blurRadius: 5,
        ),
        BoxShadow(
          color: shadowDark,
          offset: isLight ? const Offset(2, 2) : const Offset(3, 3),
          blurRadius: isLight ? 6 : 8,
        ),
      ];

  @override
  VerbLivePaletteColors copyWith({
    bool? isLight,
    Color? background,
    Color? surface,
    Color? surfaceLow,
    Color? surfaceContainer,
    Color? surfaceBright,
    Color? surfaceLowest,
    Color? onSurface,
    Color? onSurfaceVariant,
    Color? textMuted,
    Color? outline,
    Color? border,
    Color? shadowLight,
    Color? shadowDark,
  }) {
    return VerbLivePaletteColors(
      isLight: isLight ?? this.isLight,
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceLow: surfaceLow ?? this.surfaceLow,
      surfaceContainer: surfaceContainer ?? this.surfaceContainer,
      surfaceBright: surfaceBright ?? this.surfaceBright,
      surfaceLowest: surfaceLowest ?? this.surfaceLowest,
      onSurface: onSurface ?? this.onSurface,
      onSurfaceVariant: onSurfaceVariant ?? this.onSurfaceVariant,
      textMuted: textMuted ?? this.textMuted,
      outline: outline ?? this.outline,
      border: border ?? this.border,
      shadowLight: shadowLight ?? this.shadowLight,
      shadowDark: shadowDark ?? this.shadowDark,
    );
  }

  @override
  VerbLivePaletteColors lerp(ThemeExtension<VerbLivePaletteColors>? other, double t) {
    if (other is! VerbLivePaletteColors) return this;
    return VerbLivePaletteColors(
      isLight: t < 0.5 ? isLight : other.isLight,
      background: Color.lerp(background, other.background, t) ?? background,
      surface: Color.lerp(surface, other.surface, t) ?? surface,
      surfaceLow: Color.lerp(surfaceLow, other.surfaceLow, t) ?? surfaceLow,
      surfaceContainer: Color.lerp(surfaceContainer, other.surfaceContainer, t) ?? surfaceContainer,
      surfaceBright: Color.lerp(surfaceBright, other.surfaceBright, t) ?? surfaceBright,
      surfaceLowest: Color.lerp(surfaceLowest, other.surfaceLowest, t) ?? surfaceLowest,
      onSurface: Color.lerp(onSurface, other.onSurface, t) ?? onSurface,
      onSurfaceVariant: Color.lerp(onSurfaceVariant, other.onSurfaceVariant, t) ?? onSurfaceVariant,
      textMuted: Color.lerp(textMuted, other.textMuted, t) ?? textMuted,
      outline: Color.lerp(outline, other.outline, t) ?? outline,
      border: Color.lerp(border, other.border, t) ?? border,
      shadowLight: Color.lerp(shadowLight, other.shadowLight, t) ?? shadowLight,
      shadowDark: Color.lerp(shadowDark, other.shadowDark, t) ?? shadowDark,
    );
  }
}

/// Neumorphic Audio System Theme Tokens
/// Supporting Dark Neumorphic (OLED, Midnight, Charcoal) and Light Neumorphic modes
class AppTheme {
  AppTheme._();

  static const VerbLivePaletteColors oledPalette = VerbLivePaletteColors(
    isLight: false,
    background: Color(0xFF0A0B0E),
    surface: Color(0xFF111318),
    surfaceLow: Color(0xFF14161D),
    surfaceContainer: Color(0xFF1A1C23),
    surfaceBright: Color(0xFF333640),
    surfaceLowest: Color(0xFF050608),
    onSurface: Color(0xFFE6E8F0),
    onSurfaceVariant: Color(0xFFD5C8C6),
    textMuted: Color(0xFF9499AB),
    outline: Color(0xFFA78A86),
    border: Color(0x18FFFFFF),
    shadowLight: Color(0x0AFFFFFF),
    shadowDark: Color(0xA6000000),
  );

  static const VerbLivePaletteColors midnightPalette = VerbLivePaletteColors(
    isLight: false,
    background: Color(0xFF0B1020),
    surface: Color(0xFF111930),
    surfaceLow: Color(0xFF131D36),
    surfaceContainer: Color(0xFF172340),
    surfaceBright: Color(0xFF2D406D),
    surfaceLowest: Color(0xFF060A15),
    onSurface: Color(0xFFEEF2FF),
    onSurfaceVariant: Color(0xFFC7D5F2),
    textMuted: Color(0xFF8FA4CF),
    outline: Color(0xFF8BA0C9),
    border: Color(0x29749BE0),
    shadowLight: Color(0x14749BE0),
    shadowDark: Color(0xB3040712),
  );

  static const VerbLivePaletteColors charcoalPalette = VerbLivePaletteColors(
    isLight: false,
    background: Color(0xFF18191E),
    surface: Color(0xFF202228),
    surfaceLow: Color(0xFF23252C),
    surfaceContainer: Color(0xFF292C34),
    surfaceBright: Color(0xFF3F434F),
    surfaceLowest: Color(0xFF101115),
    onSurface: Color(0xFFF3F4F6),
    onSurfaceVariant: Color(0xFFD1D5DB),
    textMuted: Color(0xFF9CA3AF),
    outline: Color(0xFFA1A1AA),
    border: Color(0x1CFFFFFF),
    shadowLight: Color(0x12FFFFFF),
    shadowDark: Color(0x99090A0D),
  );

  static const VerbLivePaletteColors lightPalette = VerbLivePaletteColors(
    isLight: true,
    background: Color(0xFFEEF1F7),
    surface: Color(0xFFFAFBFE),
    surfaceLow: Color(0xFFE5EAF3),
    surfaceContainer: Color(0xFFFFFFFF),
    surfaceBright: Color(0xFFD4DCE9),
    surfaceLowest: Color(0xFFE0E5EF),
    onSurface: Color(0xFF171A24),
    onSurfaceVariant: Color(0xFF474E5E),
    textMuted: Color(0xFF60687A),
    outline: Color(0xFF7B8394),
    border: Color(0x18000000),
    shadowLight: Color(0xFFFFFFFF),
    shadowDark: Color(0x309CA3AF),
  );

  static VerbLivePaletteColors resolvePalette(String palette, {Brightness? brightness}) {
    if (brightness == Brightness.light || palette == 'light') {
      return lightPalette;
    }
    switch (palette) {
      case 'midnight':
        return midnightPalette;
      case 'charcoal':
        return charcoalPalette;
      case 'oled':
      default:
        return oledPalette;
    }
  }

  static VerbLivePaletteColors paletteOf(BuildContext context) {
    final theme = Theme.of(context);
    final ext = theme.extension<VerbLivePaletteColors>();
    if (ext != null) return ext;
    return theme.brightness == Brightness.light ? lightPalette : oledPalette;
  }

  // Core Palettes (Default OLED Dark)
  static const Color background = Color(0xFF111318);
  static const Color surface = Color(0xFF111318);
  static const Color surfaceDim = Color(0xFF0C0E13);
  static const Color surfaceContainerLowest = Color(0xFF0C0E13);
  static const Color surfaceContainerLow = Color(0xFF1A1B21);
  static const Color surfaceContainer = Color(0xFF1E2025);
  static const Color surfaceContainerHigh = Color(0xFF282A2F);
  static const Color surfaceContainerHighest = Color(0xFF33353A);
  static const Color surfaceBright = Color(0xFF37393F);

  // Midnight Navy Palette
  static const Color midnightBg = Color(0xFF0B101E);
  static const Color midnightSurface = Color(0xFF131A2C);
  static const Color midnightLowest = Color(0xFF070B16);

  // Charcoal Slate Palette
  static const Color charcoalBg = Color(0xFF16171B);
  static const Color charcoalSurface = Color(0xFF212228);
  static const Color charcoalLowest = Color(0xFF0E0F12);

  // Light Neumorphic Palette
  static const Color lightBg = Color(0xFFF2F4F8);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightContainer = Color(0xFFFFFFFF);
  static const Color lightLowest = Color(0xFFE5E9F0);
  static const Color lightText = Color(0xFF1A1C23);
  static const Color lightTextMuted = Color(0xFF6B7280);

  // Primary Coral Accent
  static const Color primaryColor = Color(0xFFFB725E);
  static const Color primaryContainer = Color(0xFFFB725E);
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color onPrimaryContainer = Color(0xFF6D0803);
  static const Color primaryTint = Color(0xFFFFB4A8);

  // Secondary Accent (Neural / AI / Model highlights)
  static const Color secondaryColor = Color(0xFFCEBDFF);
  static const Color secondaryContainer = Color(0xFF4F319C);
  static const Color onSecondary = Color(0xFF381385);
  static const Color onSecondaryContainer = Color(0xFFBEA8FF);

  // Tertiary / Status Green (Active listening / offline ready)
  static const Color tertiaryColor = Color(0xFF4AE176);
  static const Color tertiaryContainer = Color(0xFF00B452);
  static const Color onTertiary = Color(0xFF003915);
  static const Color onTertiaryContainer = Color(0xFF003D17);

  // Error
  static const Color errorColor = Color(0xFFFFB4AB);
  static const Color errorContainer = Color(0xFF93000A);
  static const Color onError = Color(0xFF690005);

  // Text & Outline
  static const Color onSurface = Color(0xFFE2E2E9);
  static const Color onSurfaceVariant = Color(0xFFDFBFBA);
  static const Color outline = Color(0xFFA78A86);
  static const Color outlineVariant = Color(0xFF58413E);
  static const Color textMuted = Color(0xFF9499AB);
  static const Color textMutedDark = Color(0xFF616678);

  // Dark Neumorphic Shadows
  static List<BoxShadow> get neuConvexShadow => const [
        BoxShadow(
          color: Color(0x0AFFFFFF),
          offset: Offset(-3, -3),
          blurRadius: 8,
        ),
        BoxShadow(
          color: Color(0x99000000),
          offset: Offset(5, 5),
          blurRadius: 14,
        ),
      ];

  static List<BoxShadow> get neuConvexSmShadow => const [
        BoxShadow(
          color: Color(0x0AFFFFFF),
          offset: Offset(-2, -2),
          blurRadius: 5,
        ),
        BoxShadow(
          color: Color(0x80000000),
          offset: Offset(3, 3),
          blurRadius: 8,
        ),
      ];

  // Light Neumorphic Shadows
  static List<BoxShadow> get neuLightConvexShadow => const [
        BoxShadow(
          color: Color(0xFFFFFFFF),
          offset: Offset(-3, -3),
          blurRadius: 8,
        ),
        BoxShadow(
          color: Color(0x2E9CA3AF),
          offset: Offset(4, 4),
          blurRadius: 10,
        ),
      ];

  static List<BoxShadow> get neuLightConvexSmShadow => const [
        BoxShadow(
          color: Color(0xFFFFFFFF),
          offset: Offset(-2, -2),
          blurRadius: 5,
        ),
        BoxShadow(
          color: Color(0x269CA3AF),
          offset: Offset(2, 2),
          blurRadius: 6,
        ),
      ];

  static List<BoxShadow> get neuCoralGlow => const [
        BoxShadow(
          color: Color(0x59FB725E),
          offset: Offset(0, 6),
          blurRadius: 20,
        ),
      ];

  static List<BoxShadow> get neuIslandShadow => const [
        BoxShadow(
          color: Color(0x0DFFFFFF),
          offset: Offset(-3, -3),
          blurRadius: 8,
        ),
        BoxShadow(
          color: Color(0xBF000000),
          offset: Offset(8, 12),
          blurRadius: 24,
        ),
      ];

  static const String fontFamily = 'Plus Jakarta Sans';

  static TextTheme _buildTextTheme(Color textColor, Color textMutedColor) {
    return TextTheme(
      displayLarge: TextStyle(
        fontFamily: fontFamily,
        fontSize: 32,
        fontWeight: FontWeight.w700,
        height: 40 / 32,
        letterSpacing: -0.64,
        color: textColor,
      ),
      headlineLarge: TextStyle(
        fontFamily: fontFamily,
        fontSize: 24,
        fontWeight: FontWeight.w700,
        height: 32 / 24,
        letterSpacing: -0.24,
        color: textColor,
      ),
      headlineMedium: TextStyle(
        fontFamily: fontFamily,
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: 28 / 20,
        color: textColor,
      ),
      headlineSmall: TextStyle(
        fontFamily: fontFamily,
        fontSize: 18,
        fontWeight: FontWeight.w600,
        height: 24 / 18,
        color: textColor,
      ),
      titleLarge: TextStyle(
        fontFamily: fontFamily,
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: 28 / 20,
        color: textColor,
      ),
      titleMedium: TextStyle(
        fontFamily: fontFamily,
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 24 / 16,
        color: textColor,
      ),
      titleSmall: TextStyle(
        fontFamily: fontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w500,
        height: 20 / 14,
        color: textColor,
      ),
      bodyLarge: TextStyle(
        fontFamily: fontFamily,
        fontSize: 16,
        fontWeight: FontWeight.w400,
        height: 24 / 16,
        color: textColor,
      ),
      bodyMedium: TextStyle(
        fontFamily: fontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 20 / 14,
        color: textColor,
      ),
      bodySmall: TextStyle(
        fontFamily: fontFamily,
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 16 / 12,
        color: textMutedColor,
      ),
      labelLarge: TextStyle(
        fontFamily: fontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 20 / 14,
        letterSpacing: 0.14,
        color: textColor,
      ),
      labelMedium: TextStyle(
        fontFamily: fontFamily,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        height: 16 / 12,
        letterSpacing: 0.24,
        color: textMutedColor,
      ),
      labelSmall: TextStyle(
        fontFamily: fontFamily,
        fontSize: 10,
        fontWeight: FontWeight.w700,
        height: 14 / 10,
        letterSpacing: 0.4,
        color: textMutedColor,
      ),
    );
  }

  static ThemeData get darkTheme => getDarkTheme(palette: 'oled');

  static ThemeData get lightTheme {
    const pal = lightPalette;
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      fontFamily: fontFamily,
      extensions: const [lightPalette],
      textTheme: _buildTextTheme(pal.onSurface, pal.textMuted),
      scaffoldBackgroundColor: pal.background,
      canvasColor: pal.background,
      dialogTheme: DialogThemeData(backgroundColor: pal.surfaceContainer),
      bottomSheetTheme: BottomSheetThemeData(backgroundColor: pal.surfaceContainer),
      dividerColor: pal.border,
      colorScheme: ColorScheme.light(
        primary: primaryColor,
        onPrimary: onPrimary,
        primaryContainer: primaryContainer,
        secondary: const Color(0xFF6B4FAA),
        tertiary: const Color(0xFF138A36),
        surface: pal.surfaceContainer,
        onSurface: pal.onSurface,
        surfaceContainerHighest: pal.surfaceLowest,
        outline: pal.outline,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: pal.background,
        foregroundColor: pal.onSurface,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: pal.onSurface,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: pal.surfaceContainer,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryColor,
          foregroundColor: onPrimary,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(9999),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 16,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
          ),
        ),
      ),
    );
  }

  static ThemeData getDarkTheme({String palette = 'oled'}) {
    final pal = palette == 'light'
        ? oledPalette
        : resolvePalette(palette, brightness: Brightness.dark);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: fontFamily,
      extensions: [pal],
      textTheme: _buildTextTheme(pal.onSurface, pal.textMuted),
      scaffoldBackgroundColor: pal.background,
      canvasColor: pal.background,
      dialogTheme: DialogThemeData(backgroundColor: pal.surfaceContainer),
      bottomSheetTheme: BottomSheetThemeData(backgroundColor: pal.surfaceContainer),
      dividerColor: pal.border,
      colorScheme: ColorScheme.dark(
        primary: primaryColor,
        onPrimary: onPrimary,
        primaryContainer: primaryContainer,
        onPrimaryContainer: onPrimaryContainer,
        secondary: secondaryColor,
        onSecondary: onSecondary,
        secondaryContainer: secondaryContainer,
        onSecondaryContainer: onSecondaryContainer,
        tertiary: tertiaryColor,
        onTertiary: onTertiary,
        error: errorColor,
        onError: onError,
        surface: pal.surfaceContainer,
        onSurface: pal.onSurface,
        surfaceContainerHighest: pal.surfaceBright,
        outline: pal.outline,
        outlineVariant: outlineVariant,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: pal.background,
        foregroundColor: pal.onSurface,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: pal.onSurface,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: pal.surfaceContainer,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryColor,
          foregroundColor: onPrimary,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(9999),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 16,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
          ),
        ),
      ),
    );
  }
}
