import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';

import '../core/constants/app_constants.dart';
import '../core/constants/language_constants.dart';
import '../core/theme/app_theme.dart';
import '../models/enums.dart';
import '../models/subtitle_style.dart';
import '../core/providers/app_providers.dart';
import '../widgets/neu_widgets.dart';

class CustomizeScreen extends ConsumerWidget {
  const CustomizeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style = ref.watch(subtitleStyleProvider);
    final notifier = ref.read(subtitleStyleProvider.notifier);
    final captionMode = ref.watch(captionModeProvider);
    final targetLang = ref.watch(targetLanguageProvider);
    final pal = AppTheme.paletteOf(context);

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
          'Subtitle Studio',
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
            child: TextButton.icon(
              onPressed: () => notifier.reset(),
              icon: const Icon(Icons.restart_alt_rounded, size: 16),
              label: const Text('Reset'),
              style: TextButton.styleFrom(
                foregroundColor: AppTheme.primaryColor,
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Live Video Overlay Preview Canvas ──
            _buildLivePreviewCard(pal, style, captionMode, targetLang),
            const SizedBox(height: 16),

            // ── Typography & Text Size Control ──
            NeuCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.format_size_rounded,
                              size: 18, color: AppTheme.primaryColor),
                          const SizedBox(width: 8),
                          Text(
                            'Text Size',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: pal.onSurface,
                            ),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: pal.surfaceLowest,
                          borderRadius: BorderRadius.circular(9999),
                        ),
                        child: Text(
                          '${style.fontSize.round()} sp',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: style.fontSize.clamp(
                        AppConstants.minFontSize, AppConstants.maxFontSize),
                    min: AppConstants.minFontSize,
                    max: AppConstants.maxFontSize,
                    divisions: 24,
                    activeColor: AppTheme.primaryColor,
                    inactiveColor: pal.surfaceLowest,
                    onChanged: (val) => notifier.updateFontSize(val),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // ── Text Color Presets ──
            NeuCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.palette_rounded,
                          size: 18, color: AppTheme.primaryColor),
                      const SizedBox(width: 8),
                      Text(
                        'Text Color',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: pal.onSurface,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _buildColorSwatch(
                        pal: pal,
                        color: Colors.white,
                        label: 'White',
                        isSelected: style.textColor.toARGB32() ==
                            Colors.white.toARGB32(),
                        onTap: () => notifier.updateTextColor(Colors.white),
                      ),
                      const SizedBox(width: 8),
                      _buildColorSwatch(
                        pal: pal,
                        color: const Color(0xFFFDE047), // Yellow
                        label: 'Yellow',
                        isSelected: style.textColor.toARGB32() ==
                            const Color(0xFFFDE047).toARGB32(),
                        onTap: () => notifier
                            .updateTextColor(const Color(0xFFFDE047)),
                      ),
                      const SizedBox(width: 8),
                      _buildColorSwatch(
                        pal: pal,
                        color: const Color(0xFF38BDF8), // Cyan
                        label: 'Cyan',
                        isSelected: style.textColor.toARGB32() ==
                            const Color(0xFF38BDF8).toARGB32(),
                        onTap: () => notifier
                            .updateTextColor(const Color(0xFF38BDF8)),
                      ),
                      const SizedBox(width: 8),
                      _buildColorSwatch(
                        pal: pal,
                        color: AppTheme.primaryColor, // Coral
                        label: 'Coral',
                        isSelected: style.textColor.toARGB32() ==
                            AppTheme.primaryColor.toARGB32(),
                        onTap: () =>
                            notifier.updateTextColor(AppTheme.primaryColor),
                      ),
                      const Spacer(),
                      // Custom Color Picker Button
                      NeuIconButton(
                        icon: Icons.colorize_rounded,
                        size: 36,
                        iconSize: 18,
                        tooltip: 'Custom Color',
                        onPressed: () {
                          _showColorDialog(
                            context,
                            pal,
                            style.textColor,
                            (c) => notifier.updateTextColor(c),
                          );
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // ── Background Opacity & Outline ──
            NeuCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.opacity_rounded,
                              size: 18, color: AppTheme.primaryColor),
                          const SizedBox(width: 8),
                          Text(
                            'Background Opacity',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: pal.onSurface,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '${(style.backgroundOpacity * 100).round()}%',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: style.backgroundOpacity.clamp(0.0, 1.0),
                    min: 0.0,
                    max: 1.0,
                    divisions: 20,
                    activeColor: AppTheme.primaryColor,
                    inactiveColor: pal.surfaceLowest,
                    onChanged: (val) => notifier.updateBackgroundOpacity(val),
                  ),
                  Divider(color: pal.border),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    onTap: () => notifier.toggleOutline(!style.hasOutline),
                    title: Text(
                      'Black Outline Shadow',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: pal.onSurface,
                      ),
                    ),
                    subtitle: Text(
                      'Maximizes legibility on bright backgrounds',
                      style: TextStyle(fontSize: 11, color: pal.textMuted),
                    ),
                    trailing: LiquidMorphSwitch(
                      value: style.hasOutline,
                      onChanged: (val) => notifier.toggleOutline(val),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // ── Window Width & Position ──
            NeuCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.aspect_ratio_rounded,
                              size: 18, color: AppTheme.primaryColor),
                          const SizedBox(width: 8),
                          Text(
                            'Overlay Window Width',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: pal.onSurface,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '${(style.windowWidth * 100).round()}%',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: style.windowWidth.clamp(0.5, 1.0),
                    min: 0.5,
                    max: 1.0,
                    divisions: 10,
                    activeColor: AppTheme.primaryColor,
                    inactiveColor: pal.surfaceLowest,
                    onChanged: (val) => notifier.updateWindowWidth(val),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.vertical_align_bottom_rounded,
                              size: 18, color: AppTheme.primaryColor),
                          const SizedBox(width: 8),
                          Text(
                            'Bottom Offset Position',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: pal.onSurface,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '${style.bottomOffset.round()} dp',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: style.bottomOffset.clamp(20.0, 300.0),
                    min: 20.0,
                    max: 300.0,
                    divisions: 28,
                    activeColor: AppTheme.primaryColor,
                    inactiveColor: pal.surfaceLowest,
                    onChanged: (val) => notifier.updateBottomOffset(val),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildLivePreviewCard(
      VerbLivePaletteColors pal,
      SubtitleStyle style,
      CaptionMode captionMode,
      SupportedLanguage targetLang) {
    final greenColor =
        pal.isLight ? const Color(0xFF138A36) : AppTheme.tertiaryColor;
    return NeuCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.visibility_rounded,
                      size: 15, color: AppTheme.primaryColor),
                  const SizedBox(width: 6),
                  Text(
                    'Live Video Overlay Preview',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: pal.onSurface,
                    ),
                  ),
                ],
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: greenColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Row(
                  children: [
                    Icon(Icons.circle, size: 6, color: greenColor),
                    const SizedBox(width: 4),
                    Text(
                      'Real-time Feed',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: greenColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Cinematic video simulation box
          Container(
            width: double.infinity,
            height: 160,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: const LinearGradient(
                colors: [Color(0xFF1E2230), Color(0xFF0E1016)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.08),
              ),
            ),
            child: Stack(
              children: [
                // Top video player overlay chips
                Positioned(
                  top: 10,
                  left: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(9999),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            color: AppTheme.primaryColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        const Text(
                          '1080p • Ep. 14 Streaming',
                          style: TextStyle(
                            fontSize: 10,
                            color: Colors.white,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Center floating subtitle card
                Center(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 16),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: style.backgroundColor
                          .withValues(alpha: style.backgroundOpacity),
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.5),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (captionMode == CaptionMode.both ||
                            captionMode == CaptionMode.original)
                          Text(
                            'This is a live subtitle preview.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: style.fontSize * 0.8,
                              color: style.textColor.withValues(alpha: 0.75),
                              shadows: style.hasOutline
                                  ? const [
                                      Shadow(
                                        offset: Offset(1, 1),
                                        blurRadius: 2,
                                        color: Colors.black,
                                      ),
                                    ]
                                  : null,
                            ),
                          ),
                        if (captionMode == CaptionMode.both ||
                            captionMode == CaptionMode.translation)
                          Text(
                            targetLang.code == 'ta'
                                ? 'இது உண்மையிலேயே அற்புதம்!'
                                : targetLang.code == 'hi'
                                    ? 'यह वास्तव में अद्भुत है!'
                                    : 'Subtitles streaming seamlessly.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: style.fontSize,
                              fontWeight: FontWeight.bold,
                              color: style.textColor,
                              shadows: style.hasOutline
                                  ? const [
                                      Shadow(
                                        offset: Offset(1, 1),
                                        blurRadius: 2,
                                        color: Colors.black,
                                      ),
                                    ]
                                  : null,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                // Drag handle pill at bottom of overlay preview
                Positioned(
                  bottom: 6,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      width: 32,
                      height: 3,
                      decoration: BoxDecoration(
                        color: Colors.white30,
                        borderRadius: BorderRadius.circular(9999),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildColorSwatch({
    required VerbLivePaletteColors pal,
    required Color color,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: pal.surfaceLowest,
          borderRadius: BorderRadius.circular(9999),
          border: Border.all(
            color: isSelected ? AppTheme.primaryColor : pal.border,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.black26),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: isSelected ? pal.onSurface : pal.outline,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showColorDialog(
    BuildContext context,
    VerbLivePaletteColors pal,
    Color current,
    ValueChanged<Color> onSelected,
  ) {
    Color picked = current;
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: pal.surfaceContainer,
          title: Text(
            'Custom Color Picker',
            style: TextStyle(color: pal.onSurface),
          ),
          content: SingleChildScrollView(
            child: BlockPicker(
              pickerColor: picked,
              onColorChanged: (c) => picked = c,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                onSelected(picked);
                Navigator.pop(dialogContext);
              },
              child: const Text('Select'),
            ),
          ],
        );
      },
    );
  }
}
