import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/constants/app_constants.dart';
import '../core/constants/language_constants.dart';
import '../core/theme/app_theme.dart';
import '../models/enums.dart';
import '../core/providers/app_providers.dart';
import '../services/session_manager.dart';
import '../widgets/neu_widgets.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _selectedTabIndex = 0;
  Timer? _ticker;
  int _elapsedSeconds = 0;

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _startTimer() {
    _ticker?.cancel();
    _elapsedSeconds = 0;
    _ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() {
          _elapsedSeconds++;
        });
      }
    });
  }

  void _stopTimer() {
    _ticker?.cancel();
    _ticker = null;
    _elapsedSeconds = 0;
  }

  String _formatTimer(int totalSeconds) {
    final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final sessionState = ref.watch(sessionStateProvider);
    final isCapturing = sessionState == SessionState.capturing ||
        sessionState == SessionState.processing;
    final pal = AppTheme.paletteOf(context);

    ref.listen<SessionState>(sessionStateProvider, (prev, next) {
      if (next == SessionState.idle || next == SessionState.error) {
        _stopTimer();
      }
    });

    return Scaffold(
      backgroundColor: pal.background,
      appBar: _buildAppBar(context, isCapturing, pal),
      body: SafeArea(
        child: _selectedTabIndex == 1
            ? _buildCaptionsTab(context, isCapturing, sessionState, pal)
            : _buildHomeTab(context, isCapturing, sessionState),
      ),
      bottomNavigationBar: _buildBottomNav(context, isCapturing, pal),
    );
  }

  Widget _buildHomeTab(
      BuildContext context, bool isCapturing, SessionState sessionState) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Active Session Hero Island ──
          if (isCapturing) ...[
            _buildActiveSessionIsland(sessionState),
            const SizedBox(height: 14),
          ],

          // ── Listen to Source Card ──
          _buildListenToSourceCard(isCapturing),
          const SizedBox(height: 12),

          // ── Languages Dual-Bay Card ──
          _buildLanguagesCard(),
          const SizedBox(height: 12),

          // ── Captions Display Mode Card ──
          _buildCaptionModeCard(),
          const SizedBox(height: 20),

          // ── Primary Action Pill (Coral Glow CTA) ──
          _buildActionPill(isCapturing),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildCaptionsTab(
      BuildContext context,
      bool isCapturing,
      SessionState sessionState,
      VerbLivePaletteColors pal) {
    final originalText = ref.watch(currentOriginalTextProvider);
    final translatedText = ref.watch(currentTranslatedTextProvider);
    final sourceLang = ref.watch(sourceLanguageProvider);
    final targetLang = ref.watch(targetLanguageProvider);
    final captionMode = ref.watch(captionModeProvider);
    final greenColor =
        pal.isLight ? const Color(0xFF138A36) : AppTheme.tertiaryColor;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Header Status Banner ──
          NeuCard(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: pal.surfaceLowest,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Center(
                    child: Icon(
                      Icons.subtitles_rounded,
                      color: isCapturing ? greenColor : AppTheme.primaryColor,
                      size: 24,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            isCapturing
                                ? 'Live Caption Stream'
                                : 'Caption Studio',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: pal.onSurface,
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (isCapturing)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: greenColor.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'ACTIVE',
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.bold,
                                  color: greenColor,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        isCapturing
                            ? 'Capture Time: ${_formatTimer(_elapsedSeconds)} • ${sourceLang.name} ➔ ${targetLang.name}'
                            : 'Real-time multilingual live captions & floating overlay',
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

          // ── Live Streamed Subtitles Container ──
          NeuCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.closed_caption_rounded,
                          size: 18,
                          color: AppTheme.primaryColor,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${sourceLang.name.toUpperCase()} ➔ ${targetLang.name.toUpperCase()}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.8,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                      ],
                    ),
                    if (isCapturing) const NeuWaveform(isAnimating: true),
                  ],
                ),
                Divider(color: pal.border, height: 24),

                // Original Speech (if mode is Both or Original)
                if (captionMode == CaptionMode.both ||
                    captionMode == CaptionMode.original) ...[
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: pal.surfaceLowest,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          sourceLang.code.toUpperCase(),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: pal.textMuted,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Original Speech',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: pal.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: pal.surfaceLowest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      originalText.isNotEmpty
                          ? originalText
                          : (isCapturing
                              ? 'Listening for speech...'
                              : 'Tap "Start Live Captions" to transcribe speech here.'),
                      style: TextStyle(
                        fontSize: 14,
                        fontStyle: FontStyle.italic,
                        color: originalText.isNotEmpty
                            ? pal.onSurfaceVariant
                            : pal.textMuted,
                        height: 1.4,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                // Translated Speech (if mode is Both or Translation)
                if (captionMode == CaptionMode.both ||
                    captionMode == CaptionMode.translation) ...[
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryColor.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          targetLang.code.toUpperCase(),
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Live Translation (${targetLang.name})',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: pal.surfaceLowest,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppTheme.primaryColor.withValues(alpha: 0.25),
                        width: 1,
                      ),
                    ),
                    child: Text(
                      translatedText.isNotEmpty
                          ? translatedText
                          : (isCapturing
                              ? 'Translating dialogue live...'
                              : 'Subtitles will appear here with zero cloud latency.'),
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: translatedText.isNotEmpty
                            ? pal.onSurface
                            : pal.textMuted,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),

          // ── Action Button ──
          _buildActionPill(isCapturing),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(
      BuildContext context, bool isCapturing, VerbLivePaletteColors pal) {
    final greenColor =
        pal.isLight ? const Color(0xFF138A36) : AppTheme.tertiaryColor;
    final themeMode = ref.watch(themeModeProvider);
    final currentPalette = ref.watch(visualPaletteProvider);
    final isDark = themeMode == ThemeMode.dark;

    return AppBar(
      backgroundColor: pal.background,
      foregroundColor: pal.onSurface,
      elevation: 0,
      titleSpacing: 14,
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: Colors.black,
              shape: BoxShape.circle,
              border: Border.all(
                color: AppTheme.primaryColor.withValues(alpha: 0.35),
                width: 1.5,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Image.asset(
              'assets/images/logo.png',
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const Icon(
                Icons.graphic_eq_rounded,
                color: AppTheme.primaryColor,
                size: 17,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              AppConstants.appName,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                letterSpacing: -0.3,
                color: pal.onSurface,
              ),
            ),
          ),
          const SizedBox(width: 7),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: isCapturing
                  ? greenColor.withValues(alpha: 0.15)
                  : pal.surfaceLowest,
              borderRadius: BorderRadius.circular(9999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: isCapturing
                        ? greenColor
                        : pal.outline.withValues(alpha: 0.6),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  isCapturing ? 'LIVE' : 'Ready',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: isCapturing ? greenColor : pal.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        Center(
          child: LiquidMorphThemeToggle(
            key: const Key('top_theme_toggle'),
            isDark: isDark,
            onChanged: (nextIsDark) {
              final nextMode = nextIsDark ? ThemeMode.dark : ThemeMode.light;
              final nextPalette = !nextIsDark
                  ? 'light'
                  : (currentPalette == 'light' ? 'oled' : currentPalette);
              ref.read(themeModeProvider.notifier).state = nextMode;
              ref.read(visualPaletteProvider.notifier).state = nextPalette;
              AppPreferences.saveTheme(nextMode, nextPalette);
            },
          ),
        ),
        const SizedBox(width: 8),
        NeuIconButton(
          icon: Icons.history_rounded,
          tooltip: 'History',
          onPressed: () => Navigator.pushNamed(context, '/history'),
        ),
        const SizedBox(width: 12),
      ],
    );
  }

  /// Active Running Session Island
  Widget _buildActiveSessionIsland(SessionState state) {
    final originalText = ref.watch(currentOriginalTextProvider);
    final translatedText = ref.watch(currentTranslatedTextProvider);
    final pal = AppTheme.paletteOf(context);
    final greenColor =
        pal.isLight ? const Color(0xFF138A36) : AppTheme.tertiaryColor;

    return Container(
      decoration: BoxDecoration(
        color: pal.surfaceLow,
        borderRadius: BorderRadius.circular(20),
        boxShadow: pal.convexShadow,
        border: Border.all(
          color: AppTheme.primaryColor.withValues(alpha: 0.35),
          width: 1.2,
        ),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const NeuWaveform(isAnimating: true),
              const SizedBox(width: 8),
              Text(
                _formatTimer(_elapsedSeconds),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: pal.onSurface,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: greenColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: greenColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'ACTIVE',
                      style: TextStyle(
                        fontSize: 9.5,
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
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: pal.surfaceLowest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (originalText.isNotEmpty) ...[
                  Text(
                    originalText,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: pal.onSurfaceVariant.withValues(alpha: 0.85),
                    ),
                  ),
                  const SizedBox(height: 3),
                ],
                Text(
                  translatedText.isNotEmpty
                      ? translatedText
                      : 'Listening for speech...',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: translatedText.isNotEmpty
                        ? pal.onSurface
                        : pal.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Clean Audio Source Selection Card
  Widget _buildListenToSourceCard(bool isCapturing) {
    final audioSource = ref.watch(audioSourceProvider);
    final pal = AppTheme.paletteOf(context);

    void selectSource(AudioSource target) {
      if (audioSource == target) return;
      if (isCapturing) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Stop the active session before switching audio source.'),
            duration: Duration(seconds: 2),
          ),
        );
        return;
      }
      ref.read(audioSourceProvider.notifier).state = target;
    }

    return NeuCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Audio Source',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              letterSpacing: -0.2,
              color: pal.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          LiquidMorphSegmentedControl<AudioSource>(
            selectedValue: audioSource,
            onChanged: selectSource,
            items: const [
              LiquidMorphSegmentItem(
                value: AudioSource.systemAudio,
                label: 'Media Audio',
                icon: Icons.play_circle_filled_rounded,
              ),
              LiquidMorphSegmentItem(
                value: AudioSource.microphone,
                label: 'Microphone',
                icon: Icons.mic_rounded,
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Clean Languages Selection Card
  Widget _buildLanguagesCard() {
    final sourceLang = ref.watch(sourceLanguageProvider);
    final targetLang = ref.watch(targetLanguageProvider);
    final pal = AppTheme.paletteOf(context);

    return NeuCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Languages',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              letterSpacing: -0.2,
              color: pal.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              // Spoken Bay
              Expanded(
                child: _buildLanguageBay(
                  pal: pal,
                  label: 'Source',
                  language: sourceLang,
                  onTap: () => _showLanguageModal(isSource: true),
                ),
              ),
              // Tactile Swap Circle
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: NeuIconButton(
                  icon: Icons.swap_horiz_rounded,
                  iconColor: AppTheme.primaryColor,
                  size: 38,
                  iconSize: 20,
                  tooltip: 'Swap Languages',
                  onPressed: sourceLang.code == 'auto'
                      ? null
                      : () {
                          final prevSource = sourceLang;
                          final prevTarget = targetLang;
                          ref.read(sourceLanguageProvider.notifier).state =
                              prevTarget;
                          ref.read(targetLanguageProvider.notifier).state =
                              prevSource;
                        },
                ),
              ),
              // Subtitle Bay
              Expanded(
                child: _buildLanguageBay(
                  pal: pal,
                  label: 'Translate to',
                  language: targetLang,
                  onTap: () => _showLanguageModal(isSource: false),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLanguageBay({
    required VerbLivePaletteColors pal,
    required String label,
    required SupportedLanguage language,
    required VoidCallback onTap,
  }) {
    final secondaryAccent =
        pal.isLight ? const Color(0xFF5E3F9E) : AppTheme.secondaryColor;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: pal.surfaceLowest,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: pal.border,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: pal.outline,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Text(
                  language.flag,
                  style: const TextStyle(fontSize: 15),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        language.name,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: pal.onSurface,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        language.nativeName,
                        style: TextStyle(
                          fontSize: 9.5,
                          color: secondaryAccent,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.expand_more_rounded,
                  size: 16,
                  color: pal.outline,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Clean Caption Mode & Voice Output Card
  Widget _buildCaptionModeCard() {
    final captionMode = ref.watch(captionModeProvider);
    final ttsEnabled = ref.watch(ttsEnabledProvider);
    final pal = AppTheme.paletteOf(context);

    return NeuCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Display Mode',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              letterSpacing: -0.2,
              color: pal.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          LiquidMorphSegmentedControl<CaptionMode>(
            height: 36,
            selectedValue: captionMode,
            onChanged: (mode) {
              ref.read(captionModeProvider.notifier).state = mode;
            },
            items: const [
              LiquidMorphSegmentItem(value: CaptionMode.both, label: 'Both'),
              LiquidMorphSegmentItem(
                  value: CaptionMode.translation, label: 'Translation'),
              LiquidMorphSegmentItem(
                  value: CaptionMode.original, label: 'Original'),
            ],
          ),
          const SizedBox(height: 12),
          Divider(color: pal.border, height: 1),
          const SizedBox(height: 8),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              final next = !ttsEnabled;
              ref.read(ttsEnabledProvider.notifier).state = next;
              AppPreferences.saveTtsEnabled(next);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Icon(
                    ttsEnabled
                        ? Icons.volume_up_rounded
                        : Icons.volume_off_rounded,
                    size: 18,
                    color: ttsEnabled ? AppTheme.primaryColor : pal.outline,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Translated Audio Output (TTS)',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: pal.onSurface,
                          ),
                        ),
                        Text(
                          ttsEnabled
                              ? 'Speaking translated captions aloud'
                              : 'Silent subtitles only',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: pal.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  LiquidMorphSwitch(
                    value: ttsEnabled,
                    onChanged: (enabled) {
                      ref.read(ttsEnabledProvider.notifier).state = enabled;
                      AppPreferences.saveTtsEnabled(enabled);
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Primary Coral Pill Button with Luminescent Glow (coral-glow)
  Widget _buildActionPill(bool isCapturing) {
    return NeuPillButton(
      text: isCapturing ? 'Stop Captions Session' : 'Start Live Captions',
      icon: isCapturing ? Icons.stop_rounded : Icons.play_arrow_rounded,
      isDestructive: isCapturing,
      onPressed: () async {
        final sessionManager = ref.read(sessionManagerProvider);
        if (isCapturing) {
          _stopTimer();
          await sessionManager.stopSession();
        } else {
          // 1. Proactively verify microphone permission
          final micStatus = await Permission.microphone.status;
          if (!micStatus.isGranted) {
            final res = await Permission.microphone.request();
            if (!res.isGranted && mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Microphone permission is required for live audio listening.'),
                  backgroundColor: AppTheme.errorColor,
                ),
              );
              return;
            }
          }

          // 2. Proactively verify overlay permission
          final hasOverlay = await sessionManager.overlayService.hasOverlayPermission();
          if (!hasOverlay) {
            final granted = await sessionManager.overlayService.requestOverlayPermission();
            if (!granted && mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: const Text('Please enable "Display over other apps" for VerbLive.'),
                  backgroundColor: AppTheme.primaryColor,
                  action: SnackBarAction(
                    label: 'Enable',
                    textColor: Colors.white,
                    onPressed: () => sessionManager.overlayService.requestOverlayPermission(),
                  ),
                ),
              );
              return;
            }
          }

          _startTimer();
          final started = await sessionManager.startSession();
          if (!started && mounted) {
            _stopTimer();
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                    'Failed to start capture. Please check permissions and try again.'),
                backgroundColor: AppTheme.errorColor,
              ),
            );
          }
        }
      },
    );
  }

  /// Persistent Material 3 Island Navigation Bar
  Widget _buildBottomNav(
      BuildContext context, bool isCapturing, VerbLivePaletteColors pal) {
    return Container(
      decoration: BoxDecoration(
        color: pal.surfaceLow,
        border: Border(
          top: BorderSide(
            color: pal.border,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: pal.shadowDark,
            offset: const Offset(0, -4),
            blurRadius: 16,
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildNavItem(
            pal: pal,
            icon: Icons.home_rounded,
            label: 'Home',
            index: 0,
            onTap: () => setState(() => _selectedTabIndex = 0),
          ),
          _buildNavItem(
            pal: pal,
            icon: Icons.subtitles_rounded,
            label: 'Captions',
            index: 1,
            hasPing: isCapturing,
            onTap: () => setState(() => _selectedTabIndex = 1),
          ),
          _buildNavItem(
            pal: pal,
            icon: Icons.history_rounded,
            label: 'History',
            index: 2,
            onTap: () {
              Navigator.pushNamed(context, '/history');
            },
          ),
          _buildNavItem(
            pal: pal,
            icon: Icons.tune_rounded,
            label: 'Studio',
            index: 3,
            onTap: () {
              Navigator.pushNamed(context, '/customize');
            },
          ),
          _buildNavItem(
            pal: pal,
            icon: Icons.settings_rounded,
            label: 'Settings',
            index: 4,
            onTap: () {
              Navigator.pushNamed(context, '/settings');
            },
          ),
        ],
      ),
    );
  }

  Widget _buildNavItem({
    required VerbLivePaletteColors pal,
    required IconData icon,
    required String label,
    required int index,
    required VoidCallback onTap,
    bool hasPing = false,
  }) {
    final isSelected = _selectedTabIndex == index;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppTheme.primaryColor.withValues(alpha: 0.15)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    icon,
                    size: 22,
                    color: isSelected ? AppTheme.primaryColor : pal.textMuted,
                  ),
                ),
                if (hasPing)
                  Positioned(
                    top: 2,
                    right: 2,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: AppTheme.primaryColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected ? AppTheme.primaryColor : pal.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showLanguageModal({required bool isSource}) {
    final languages = isSource
        ? LanguageConstants.sourceLanguages
        : LanguageConstants.targetLanguages;
    final current = isSource
        ? ref.read(sourceLanguageProvider)
        : ref.read(targetLanguageProvider);
    final pal = AppTheme.paletteOf(context);

    showModalBottomSheet(
      context: context,
      backgroundColor: pal.surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (modalContext) {
        final modalPal = AppTheme.paletteOf(modalContext);
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Grab handle
              Container(
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: modalPal.outline.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(9999),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: modalPal.surfaceLowest,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.translate_rounded,
                        color: AppTheme.primaryColor,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      isSource
                          ? 'Select Spoken Language'
                          : 'Select Subtitle Language',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: modalPal.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              Divider(color: modalPal.border),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: languages.length,
                  itemBuilder: (itemContext, index) {
                    final lang = languages[index];
                    final isSelected = lang.code == current.code;

                    return ListTile(
                      leading: Text(
                        lang.flag,
                        style: const TextStyle(fontSize: 22),
                      ),
                      title: Text(
                        lang.name,
                        style: TextStyle(
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: isSelected
                              ? AppTheme.primaryColor
                              : modalPal.onSurface,
                        ),
                      ),
                      subtitle: Text(
                        lang.nativeName,
                        style: TextStyle(
                          fontSize: 12,
                          color: modalPal.textMuted,
                        ),
                      ),
                      trailing: isSelected
                          ? const Icon(
                              Icons.check_circle_rounded,
                              color: AppTheme.primaryColor,
                            )
                          : null,
                      onTap: () {
                        if (isSource) {
                          ref.read(sourceLanguageProvider.notifier).state =
                              lang;
                        } else {
                          ref.read(targetLanguageProvider.notifier).state =
                              lang;
                        }
                        Navigator.pop(modalContext);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
