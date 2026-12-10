import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_theme.dart';
import '../models/enums.dart';
import '../core/providers/app_providers.dart';
import '../widgets/neu_widgets.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(processingModeProvider);
    final themeMode = ref.watch(themeModeProvider);
    final currentPalette = ref.watch(visualPaletteProvider);
    final pal = AppTheme.paletteOf(context);
    final isHybrid = mode == ProcessingMode.hybrid;
    final secondaryAccent =
        pal.isLight ? const Color(0xFF5E3F9E) : AppTheme.secondaryColor;
    final statusAccent = isHybrid
        ? secondaryAccent
        : (pal.isLight ? const Color(0xFF138A36) : AppTheme.tertiaryColor);
    final statusGreen =
        pal.isLight ? const Color(0xFF138A36) : AppTheme.tertiaryColor;

    return Scaffold(
      backgroundColor: pal.background,
      appBar: AppBar(
        backgroundColor: pal.background,
        foregroundColor: pal.onSurface,
        elevation: 0,
        leading: Padding(
          padding: const EdgeInsets.all(8.0),
          child: NeuIconButton(
            icon: Icons.arrow_back_rounded,
            onPressed: () => Navigator.pop(context),
          ),
        ),
        title: Text(
          'Settings',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            letterSpacing: -0.2,
            color: pal.onSurface,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: NeuIconButton(
              icon: Icons.info_outline_rounded,
              tooltip: 'About',
              onPressed: () => Navigator.pushNamed(context, '/about'),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Quick Status HUD Chip ──
              Container(
                decoration: BoxDecoration(
                  color: pal.surfaceContainer,
                  borderRadius: BorderRadius.circular(20),
                  border: Border(
                    left: BorderSide(color: statusAccent, width: 4),
                  ),
                  boxShadow: pal.convexShadow,
                ),
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: pal.surfaceLowest,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isHybrid
                            ? Icons.sync_alt_rounded
                            : Icons.security_rounded,
                        color: statusAccent,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                isHybrid
                                    ? 'Hybrid AI Mode Active'
                                    : 'Local Processing Active',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: pal.onSurface,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 1),
                                decoration: BoxDecoration(
                                  color: statusAccent.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(9999),
                                ),
                                child: Text(
                                  isHybrid ? 'Local + Cloud' : 'Zero Cloud Leak',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                    color: statusAccent,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isHybrid
                                ? 'On-device speech & local first, with neural cloud fallback'
                                : '100% offline speech & local translation • Zero network calls',
                            style: TextStyle(
                              fontSize: 11,
                              color: pal.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // ── AI Engine Mode ──
              NeuCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'AI PROCESSING MODE',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                        color: pal.outline,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildModeOption(
                      pal: pal,
                      title: 'Hybrid Mode (Recommended)',
                      subtitle:
                          'Local first + cloud neural translation & online STT fallback',
                      icon: Icons.sync_alt_rounded,
                      isSelected: mode == ProcessingMode.hybrid,
                      onTap: () {
                        ref.read(processingModeProvider.notifier).state =
                            ProcessingMode.hybrid;
                        AppPreferences.saveProcessingMode(
                            ProcessingMode.hybrid);
                      },
                    ),
                    Divider(color: pal.border),
                    _buildModeOption(
                      pal: pal,
                      title: 'Local On-Device Only',
                      subtitle:
                          '100% private offline mode (offline STT + local dictionary)',
                      icon: Icons.memory_rounded,
                      isSelected: mode == ProcessingMode.local,
                      onTap: () {
                        ref.read(processingModeProvider.notifier).state =
                            ProcessingMode.local;
                        AppPreferences.saveProcessingMode(ProcessingMode.local);
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // ── General Preferences ──
              NeuCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'GENERAL PREFERENCES',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                        color: pal.outline,
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Dark / Light Mode Toggle
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      onTap: () {
                        final isDark = themeMode != ThemeMode.dark;
                        final nextMode =
                            isDark ? ThemeMode.dark : ThemeMode.light;
                        final nextPalette = !isDark
                            ? 'light'
                            : (currentPalette == 'light'
                                ? 'oled'
                                : currentPalette);
                        ref.read(themeModeProvider.notifier).state = nextMode;
                        ref.read(visualPaletteProvider.notifier).state =
                            nextPalette;
                        AppPreferences.saveTheme(nextMode, nextPalette);
                      },
                      leading: Icon(
                        themeMode == ThemeMode.dark
                            ? Icons.dark_mode_rounded
                            : Icons.light_mode_rounded,
                        color: secondaryAccent,
                      ),
                      title: Text(
                        'Dark Mode',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: pal.onSurface,
                        ),
                      ),
                      subtitle: Text(
                        themeMode == ThemeMode.dark
                            ? 'OLED & Deep Neumorphic Theme'
                            : 'Crisp Light Neumorphic Theme',
                        style: TextStyle(fontSize: 11, color: pal.textMuted),
                      ),
                      trailing: LiquidMorphSwitch(
                        value: themeMode == ThemeMode.dark,
                        onChanged: (isDark) {
                          final nextMode =
                              isDark ? ThemeMode.dark : ThemeMode.light;
                          final nextPalette = !isDark
                              ? 'light'
                              : (currentPalette == 'light'
                                  ? 'oled'
                                  : currentPalette);
                          ref.read(themeModeProvider.notifier).state = nextMode;
                          ref.read(visualPaletteProvider.notifier).state =
                              nextPalette;
                          AppPreferences.saveTheme(nextMode, nextPalette);
                        },
                      ),
                    ),
                    Divider(color: pal.border),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      onTap: () => _showThemePaletteModal(context, ref),
                      leading: Icon(Icons.palette_rounded,
                          color: secondaryAccent),
                      title: Text(
                        'Visual Appearance',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: pal.onSurface,
                        ),
                      ),
                      subtitle: Text(
                        _getPaletteDisplayName(currentPalette),
                        style: TextStyle(fontSize: 11, color: pal.textMuted),
                      ),
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: pal.surfaceLowest,
                          borderRadius: BorderRadius.circular(9999),
                        ),
                        child: Text(
                          _getPaletteBadge(currentPalette),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: secondaryAccent,
                          ),
                        ),
                      ),
                    ),
                    Divider(color: pal.border),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      onTap: () => Navigator.pushNamed(context, '/models'),
                      leading: Icon(Icons.model_training_rounded,
                          color: secondaryAccent),
                      title: Text(
                        'Manage AI Models',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: pal.onSurface,
                        ),
                      ),
                      subtitle: Text(
                        'Download and manage offline speech & translation models',
                        style: TextStyle(fontSize: 11, color: pal.textMuted),
                      ),
                      trailing: Icon(Icons.chevron_right_rounded,
                          color: pal.outline),
                    ),
                    Divider(color: pal.border),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      onTap: () => Navigator.pushNamed(context, '/permissions'),
                      leading: const Icon(Icons.security_rounded,
                          color: AppTheme.primaryColor),
                      title: Text(
                        'Permissions & System Setup',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: pal.onSurface,
                        ),
                      ),
                      subtitle: Text(
                        'Audio capture, overlay window & background privileges',
                        style: TextStyle(fontSize: 11, color: pal.textMuted),
                      ),
                      trailing: Icon(Icons.chevron_right_rounded,
                          color: pal.outline),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // ── Audio & Speech Engine ──
              NeuCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SPEECH RECOGNITION & CAPTURE',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                        color: pal.outline,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.graphic_eq_rounded,
                          color: statusGreen),
                      title: Text(
                        'Sampling Rate & Buffer',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: pal.onSurface,
                        ),
                      ),
                      subtitle: Text(
                        '16 kHz • 16-bit PCM • Mono Channel',
                        style: TextStyle(fontSize: 11, color: pal.textMuted),
                      ),
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: pal.surfaceLowest,
                          borderRadius: BorderRadius.circular(9999),
                        ),
                        child: Text(
                          'Optimized',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: statusGreen,
                          ),
                        ),
                      ),
                    ),
                    Divider(color: pal.border),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.record_voice_over_rounded,
                          color: secondaryAccent),
                      title: Text(
                        'GTCRN Denoiser + Silero VAD',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: pal.onSurface,
                        ),
                      ),
                      subtitle: Text(
                        'Neural speech denoising, Silero VAD filtering & ONNX ASR',
                        style: TextStyle(fontSize: 11, color: pal.textMuted),
                      ),
                      trailing: Icon(Icons.check_circle_rounded,
                          color: statusGreen, size: 20),
                    ),
                    Divider(color: pal.border),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      onTap: () {
                        final next = !ref.read(ttsEnabledProvider);
                        ref.read(ttsEnabledProvider.notifier).state = next;
                        AppPreferences.saveTtsEnabled(next);
                      },
                      leading: Icon(
                        Icons.volume_up_rounded,
                        color: ref.watch(ttsEnabledProvider)
                            ? AppTheme.primaryColor
                            : secondaryAccent,
                      ),
                      title: Text(
                        'Translated Audio Output (TTS)',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: pal.onSurface,
                        ),
                      ),
                      subtitle: Text(
                        'Speak translated captions aloud via Android Text-to-Speech',
                        style: TextStyle(fontSize: 11, color: pal.textMuted),
                      ),
                      trailing: LiquidMorphSwitch(
                        value: ref.watch(ttsEnabledProvider),
                        onChanged: (enabled) {
                          ref.read(ttsEnabledProvider.notifier).state = enabled;
                          AppPreferences.saveTtsEnabled(enabled);
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // ── About VerbLive ──
              NeuCard(
                onTap: () => Navigator.pushNamed(context, '/about'),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: pal.surfaceLowest,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.info_outline_rounded,
                        color: AppTheme.primaryColor,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'About VerbLive',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: pal.onSurface,
                            ),
                          ),
                          Text(
                            'Version 1.0.0 • Open Source Licenses & Architecture',
                            style: TextStyle(
                              fontSize: 11,
                              color: pal.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: pal.outline),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModeOption({
    required VerbLivePaletteColors pal,
    required String title,
    required String subtitle,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Icon(icon,
                size: 20,
                color: isSelected ? AppTheme.primaryColor : pal.textMuted),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: pal.onSurface,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11,
                      color: pal.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              isSelected
                  ? Icons.check_circle_rounded
                  : Icons.circle_outlined,
              size: 20,
              color: isSelected ? AppTheme.primaryColor : pal.outline,
            ),
          ],
        ),
      ),
    );
  }

  String _getPaletteDisplayName(String palette) {
    switch (palette) {
      case 'midnight':
        return 'Midnight Navy (#0B1020)';
      case 'charcoal':
        return 'Charcoal Slate (#18191E)';
      case 'light':
        return 'Light Neumorphic (#EEF1F7)';
      case 'oled':
      default:
        return 'OLED Dark System (#0A0B0E)';
    }
  }

  String _getPaletteBadge(String palette) {
    switch (palette) {
      case 'midnight':
        return 'Midnight';
      case 'charcoal':
        return 'Charcoal';
      case 'light':
        return 'Light';
      case 'oled':
      default:
        return 'OLED';
    }
  }

  void _showThemePaletteModal(BuildContext context, WidgetRef ref) {
    final currentPalette = ref.read(visualPaletteProvider);
    final pal = AppTheme.paletteOf(context);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: pal.surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (modalContext) {
        final modalPal = AppTheme.paletteOf(modalContext);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: modalPal.outline.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(9999),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Select Visual Theme',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: modalPal.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Customized tactile surfaces & neumorphic palettes',
                  style: TextStyle(fontSize: 12, color: modalPal.textMuted),
                ),
                const SizedBox(height: 16),
                _buildPaletteTile(
                  context: modalContext,
                  ref: ref,
                  pal: modalPal,
                  title: 'OLED Dark',
                  subtitle: 'True Black (#0A0B0E) • Battery Saver',
                  color: const Color(0xFF0A0B0E),
                  paletteKey: 'oled',
                  isDark: true,
                  isSelected: currentPalette == 'oled',
                ),
                _buildPaletteTile(
                  context: modalContext,
                  ref: ref,
                  pal: modalPal,
                  title: 'Midnight Navy',
                  subtitle: 'Deep Navy Blue (#0B1020) • Cinematic',
                  color: const Color(0xFF0B1020),
                  paletteKey: 'midnight',
                  isDark: true,
                  isSelected: currentPalette == 'midnight',
                ),
                _buildPaletteTile(
                  context: modalContext,
                  ref: ref,
                  pal: modalPal,
                  title: 'Charcoal Slate',
                  subtitle: 'Neutral Graphite (#18191E) • Studio',
                  color: const Color(0xFF18191E),
                  paletteKey: 'charcoal',
                  isDark: true,
                  isSelected: currentPalette == 'charcoal',
                ),
                _buildPaletteTile(
                  context: modalContext,
                  ref: ref,
                  pal: modalPal,
                  title: 'Light Neumorphic',
                  subtitle: 'Crisp Off-White (#EEF1F7) • Daytime',
                  color: const Color(0xFFEEF1F7),
                  paletteKey: 'light',
                  isDark: false,
                  isSelected: currentPalette == 'light',
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPaletteTile({
    required BuildContext context,
    required WidgetRef ref,
    required VerbLivePaletteColors pal,
    required String title,
    required String subtitle,
    required Color color,
    required String paletteKey,
    required bool isDark,
    required bool isSelected,
  }) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: pal.outline.withValues(alpha: 0.5), width: 2),
        ),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 14,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
          color: isSelected ? AppTheme.primaryColor : pal.onSurface,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(fontSize: 11, color: pal.textMuted),
      ),
      trailing: isSelected
          ? const Icon(Icons.check_circle_rounded, color: AppTheme.primaryColor)
          : null,
      onTap: () {
        final nextMode = isDark ? ThemeMode.dark : ThemeMode.light;
        ref.read(visualPaletteProvider.notifier).state = paletteKey;
        ref.read(themeModeProvider.notifier).state = nextMode;
        AppPreferences.saveTheme(nextMode, paletteKey);
        Navigator.pop(context);
      },
    );
  }
}
