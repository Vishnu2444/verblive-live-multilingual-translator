import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/constants/language_constants.dart';
import '../core/providers/app_providers.dart';
import '../core/theme/app_theme.dart';
import '../models/enums.dart';
import '../services/permission_service.dart';
import '../widgets/neu_widgets.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  final bool isFromSettings;

  const OnboardingScreen({
    super.key,
    this.isFromSettings = false,
  });

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen>
    with WidgetsBindingObserver {
  final PermissionService _permissionService = PermissionService();
  final PageController _pageController = PageController();

  int _currentStep = 0; // 0: Welcome, 1: Languages, 2: Permissions, 3: Complete
  bool _isLoading = true;
  bool _isRequestingAll = false;
  String _currentStepNotice = '';

  bool _overlayGranted = false;
  bool _micGranted = false;
  bool _notificationGranted = false;
  bool _batteryGranted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.isFromSettings) {
      _currentStep = 2; // Jump directly to Permissions tab if opened from Settings
    }
    _refreshPermissions();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pageController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshPermissions();
    }
  }

  Future<void> _refreshPermissions() async {
    final report = await _permissionService.checkAllPermissions();
    if (mounted) {
      setState(() {
        _overlayGranted = report.overlayGranted;
        _micGranted = report.microphoneGranted;
        _notificationGranted = report.notificationGranted;
        _batteryGranted = report.batteryOptimizationIgnored;
        _isLoading = false;
      });
    }
  }

  void _nextStep() {
    if (_currentStep < 3) {
      setState(() => _currentStep++);
      _pageController.animateToPage(
        _currentStep,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } else {
      _completeOnboarding();
    }
  }

  void _prevStep() {
    if (_currentStep > 0) {
      setState(() => _currentStep--);
      _pageController.animateToPage(
        _currentStep,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  Future<void> _requestOverlay() async {
    await _permissionService.requestOverlayPermission();
    await _refreshPermissions();
  }

  Future<void> _requestMic() async {
    await _permissionService.requestMicrophonePermission();
    await _refreshPermissions();
  }

  Future<void> _requestNotification() async {
    await _permissionService.requestNotificationPermission();
    await _refreshPermissions();
  }

  Future<void> _requestBattery() async {
    await _permissionService.requestBatteryOptimization();
    await _refreshPermissions();
  }

  Future<void> _requestAll() async {
    setState(() {
      _isRequestingAll = true;
      _currentStepNotice = 'Checking permissions...';
    });

    await _permissionService.requestAllPermissionsSequentially(
      onStepStarted: (step) {
        if (mounted) {
          setState(() {
            _currentStepNotice = 'Granting $step...';
          });
        }
      },
    );

    await _refreshPermissions();

    if (mounted) {
      setState(() {
        _isRequestingAll = false;
        _currentStepNotice = '';
      });
    }
  }

  Future<void> _completeOnboarding() async {
    await _permissionService.setOnboardingCompleted(true);
    if (!mounted) return;

    if (widget.isFromSettings) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).pushReplacementNamed('/');
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    return Scaffold(
      backgroundColor: pal.background,
      body: SafeArea(
        child: _isLoading
            ? const Center(
                child: CircularProgressIndicator(color: AppTheme.primaryColor),
              )
            : Column(
                children: [
                  // App Header with Brand & Step Indicator
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 10),
                    child: _buildHeader(context, pal),
                  ),

                  // Linear Step Progress Track
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _buildProgressBar(pal),
                  ),
                  const SizedBox(height: 12),

                  // Multi-step Paging Content
                  Expanded(
                    child: PageView(
                      controller: _pageController,
                      physics: const BouncingScrollPhysics(),
                      onPageChanged: (index) {
                        setState(() => _currentStep = index);
                      },
                      children: [
                        _buildStep1Welcome(pal),
                        _buildStep2Languages(pal),
                        _buildStep3Permissions(pal),
                        _buildStep4Complete(pal),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, VerbLivePaletteColors pal) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        if (_currentStep > 0 || widget.isFromSettings)
          NeuIconButton(
            icon: Icons.arrow_back_rounded,
            onPressed: widget.isFromSettings
                ? () => Navigator.of(context).pop()
                : _prevStep,
          )
        else
          const SizedBox(width: 40),

        // Brand Identity Pill with Waveform
        NeuRecessed(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.graphic_eq_rounded,
                  color: AppTheme.primaryColor, size: 18),
              const SizedBox(width: 8),
              Text(
                'VerbLive',
                style: TextStyle(
                  color: pal.onSurface,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
        ),

        if (!widget.isFromSettings && _currentStep < 3)
          TextButton(
            onPressed: _completeOnboarding,
            child: Text(
              'Skip',
              style: TextStyle(
                color: pal.textMuted,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          )
        else
          const SizedBox(width: 40),
      ],
    );
  }

  Widget _buildProgressBar(VerbLivePaletteColors pal) {
    final List<String> stepNames = [
      'LIVE CAPTIONS',
      'LANGUAGES',
      'PERMISSIONS',
      'ALL SET'
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'STEP ${_currentStep + 1} OF 4',
              style: const TextStyle(
                color: AppTheme.primaryColor,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
            Text(
              stepNames[_currentStep],
              style: TextStyle(
                color: pal.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          height: 6,
          decoration: BoxDecoration(
            color: pal.surfaceLowest,
            borderRadius: BorderRadius.circular(3),
          ),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: (_currentStep + 1) / 4.0,
            child: Container(
              decoration: BoxDecoration(
                color: AppTheme.primaryColor,
                borderRadius: BorderRadius.circular(3),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x99FB725E),
                    blurRadius: 8,
                    spreadRadius: 1,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ── Step 1: Welcome & Real-Time Captions ──
  Widget _buildStep1Welcome(VerbLivePaletteColors pal) {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Hero Neumorphic Mock Player Frame
          NeuCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                NeuRecessed(
                  padding: const EdgeInsets.all(16),
                  borderRadius: 16,
                  color: const Color(0xFF0E1016),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: Color(0xFFEF4444),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: Color(0xFFF59E0B),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: AppTheme.tertiaryColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppTheme.primaryColor.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'LIVE AI STREAM',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.primaryColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E2025),
                          shape: BoxShape.circle,
                          boxShadow: AppTheme.neuCoralGlow,
                        ),
                        child: const Icon(
                          Icons.play_arrow_rounded,
                          color: AppTheme.primaryColor,
                          size: 32,
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Floating Live Subtitle Box Preview
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xE61A1D25),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.1),
                          ),
                        ),
                        child: const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Icon(Icons.subtitles_rounded,
                                        size: 14, color: AppTheme.primaryColor),
                                    SizedBox(width: 6),
                                    Text(
                                      'FLOATING SUBTITLE HUD',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: AppTheme.primaryColor,
                                      ),
                                    ),
                                  ],
                                ),
                                Text(
                                  'JA ➔ TA',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: AppTheme.textMuted,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: 6),
                            Text(
                              '"こんにちは、リアルタイム字幕へようこそ。"',
                              style: TextStyle(
                                fontSize: 12,
                                fontStyle: FontStyle.italic,
                                color: Colors.white70,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              '"வணக்கம், நிகழ்நேர நேரடி வசனங்களுக்கு நல்வரவு."',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          Text(
            'Real-time Captions Everywhere',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: pal.onSurface,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Generate live floating subtitles for any audio playing on your phone — YouTube, Netflix, podcasts, and social media with zero cloud lag.',
            style: TextStyle(
              fontSize: 13,
              color: pal.textMuted,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 28),

          NeuPillButton(
            text: 'Next: Language Setup',
            icon: Icons.arrow_forward_rounded,
            onPressed: _nextStep,
          ),
        ],
      ),
    );
  }

  // ── Step 2: Language Setup ──
  Widget _buildStep2Languages(VerbLivePaletteColors pal) {
    final sourceLang = ref.watch(sourceLanguageProvider);
    final targetLang = ref.watch(targetLanguageProvider);
    final captionMode = ref.watch(captionModeProvider);

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Instant Multilingual Translation',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: pal.onSurface,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Effortlessly bridge English, Tamil, Hindi, Japanese, and Korean. Switch between Original, Translated, or Dual subtitle views on the fly.',
            style: TextStyle(
              fontSize: 13,
              color: pal.textMuted,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 20),

          // Dual-bay Language Selection Card
          NeuCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SPOKEN AUDIO LANGUAGE',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                    color: pal.outline,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: LanguageConstants.sourceLanguages.map((l) {
                    final isSel = l.code == sourceLang.code;
                    return GestureDetector(
                      onTap: () {
                        ref.read(sourceLanguageProvider.notifier).state = l;
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: isSel ? AppTheme.primaryColor : pal.surfaceLowest,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: isSel ? AppTheme.neuCoralGlow : null,
                        ),
                        child: Text(
                          '${l.flag} ${l.name}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                            color: isSel ? Colors.white : pal.onSurface,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                Divider(color: pal.border, height: 24),
                Text(
                  'SUBTITLE TRANSLATION LANGUAGE',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                    color: pal.outline,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: LanguageConstants.targetLanguages.map((l) {
                    final isSel = l.code == targetLang.code;
                    return GestureDetector(
                      onTap: () {
                        ref.read(targetLanguageProvider.notifier).state = l;
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: isSel ? AppTheme.primaryColor : pal.surfaceLowest,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: isSel ? AppTheme.neuCoralGlow : null,
                        ),
                        child: Text(
                          '${l.flag} ${l.name}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                            color: isSel ? Colors.white : pal.onSurface,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Caption Mode Selector
          NeuCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CAPTION DISPLAY MODE',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                    color: pal.outline,
                  ),
                ),
                const SizedBox(height: 10),
                LiquidMorphSegmentedControl<CaptionMode>(
                  borderRadius: 12,
                  height: 38,
                  selectedValue: captionMode,
                  onChanged: (mode) =>
                      ref.read(captionModeProvider.notifier).state = mode,
                  items: CaptionMode.values
                      .map((m) => LiquidMorphSegmentItem(
                            value: m,
                            label: m.label,
                          ))
                      .toList(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          NeuPillButton(
            text: 'Next: Device Permissions',
            icon: Icons.arrow_forward_rounded,
            onPressed: _nextStep,
          ),
        ],
      ),
    );
  }

  // ── Step 3: Permissions ──
  Widget _buildStep3Permissions(VerbLivePaletteColors pal) {
    final bool allCoreGranted = _overlayGranted && _micGranted;
    final greenColor =
        pal.isLight ? const Color(0xFF138A36) : AppTheme.tertiaryColor;
    final secondaryAccent =
        pal.isLight ? const Color(0xFF5E3F9E) : AppTheme.secondaryColor;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Hero Section: Shield + Headline
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: pal.surfaceContainer,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: pal.convexShadow,
                ),
                child: const Center(
                  child: Icon(
                    Icons.verified_user_rounded,
                    color: AppTheme.primaryColor,
                    size: 28,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Allow Required Permissions',
                      style: TextStyle(
                        color: pal.onSurface,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'To generate live captions and translate speech on the fly, VerbLive requires standard Android system accesses:',
                      style: TextStyle(
                        color: pal.textMuted,
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Active Wizard Notice
          if (_isRequestingAll && _currentStepNotice.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: AppTheme.primaryColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: AppTheme.primaryColor.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    _currentStepNotice,
                    style: const TextStyle(
                      color: AppTheme.primaryColor,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // Bento Permissions List
          _buildPermissionCard(
            pal: pal,
            icon: Icons.hearing_rounded,
            iconColor: greenColor,
            title: 'Audio Capture',
            category: 'INTERNAL STREAM (ANDROID 10+)',
            description:
                'Capture internal audio directly from media applications (YouTube, Netflix, podcasts) without uploading raw sound.',
            isGranted: true,
            badgeText: 'Supported',
          ),
          const SizedBox(height: 12),

          _buildPermissionCard(
            pal: pal,
            icon: Icons.picture_in_picture_alt_rounded,
            iconColor: AppTheme.primaryColor,
            title: 'Display Over Other Apps',
            category: 'OVERLAY WIDGET (REQUIRED)',
            description:
                'Floating subtitle window to show translations on top of any video, game, or meeting. Fully resizable and draggable.',
            isGranted: _overlayGranted,
            badgeText: _overlayGranted ? 'Granted' : 'REQUIRED',
            actionText:
                _overlayGranted ? null : 'Grant Overlay Permission',
            onAction: _requestOverlay,
          ),
          const SizedBox(height: 12),

          _buildPermissionCard(
            pal: pal,
            icon: Icons.mic_rounded,
            iconColor: secondaryAccent,
            title: 'Microphone Audio',
            category: 'AUDIO INPUT & FALLBACK',
            description:
                'Transcribe real-world conversations and physical meetings nearby, or apps that restrict internal audio.',
            isGranted: _micGranted,
            badgeText: _micGranted ? 'Granted' : 'REQUIRED',
            actionText: _micGranted ? null : 'Allow Microphone',
            onAction: _requestMic,
          ),
          const SizedBox(height: 12),

          _buildPermissionCard(
            pal: pal,
            icon: Icons.notifications_active_rounded,
            iconColor: pal.textMuted,
            title: 'Background Service',
            category: 'NOTIFICATIONS & STAY AWAKE',
            description:
                'Maintains uninterrupted foreground audio capture and shows active playback controls in notification drawer.',
            isGranted: _notificationGranted || _batteryGranted,
            badgeText: (_notificationGranted || _batteryGranted)
                ? 'Active'
                : 'Recommended',
            actionText: (_notificationGranted || _batteryGranted)
                ? null
                : 'Enable Background Service',
            onAction: () async {
              await _requestNotification();
              await _requestBattery();
            },
          ),
          const SizedBox(height: 20),

          // Action Buttons
          if (!allCoreGranted) ...[
            NeuPillButton(
              text: _isRequestingAll
                  ? 'Requesting Permissions...'
                  : 'Grant All Permissions',
              icon: Icons.auto_awesome_rounded,
              onPressed: _isRequestingAll ? null : _requestAll,
            ),
            const SizedBox(height: 10),
          ],

          NeuPillButton(
            text: widget.isFromSettings
                ? 'Done & Return'
                : 'Next: Complete Setup',
            icon: Icons.arrow_forward_rounded,
            isDestructive: !allCoreGranted,
            onPressed: widget.isFromSettings ? _completeOnboarding : _nextStep,
          ),
        ],
      ),
    );
  }

  // ── Step 4: Setup Complete ──
  Widget _buildStep4Complete(VerbLivePaletteColors pal) {
    final greenColor =
        pal.isLight ? const Color(0xFF138A36) : AppTheme.tertiaryColor;
    final secondaryAccent =
        pal.isLight ? const Color(0xFF5E3F9E) : AppTheme.secondaryColor;
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 20),
          Center(
            child: Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: pal.surfaceContainer,
                shape: BoxShape.circle,
                boxShadow: AppTheme.neuCoralGlow,
                border: Border.all(
                  color: AppTheme.primaryColor.withValues(alpha: 0.3),
                  width: 2,
                ),
              ),
              child: const Icon(
                Icons.check_circle_rounded,
                color: AppTheme.primaryColor,
                size: 46,
              ),
            ),
          ),
          const SizedBox(height: 24),

          Text(
            "You're All Set!",
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: pal.onSurface,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'VerbLive is configured and ready to capture playback and display synchronized floating subtitles over other applications.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: pal.textMuted,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 32),

          NeuCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                Row(
                  children: [
                    Icon(Icons.offline_bolt_rounded,
                        color: greenColor, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'On-Device Speech & Hybrid AI',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: pal.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
                Divider(color: pal.border, height: 20),
                Row(
                  children: [
                    const Icon(Icons.layers_rounded,
                        color: AppTheme.primaryColor, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Floating Subtitles Over Any App',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: pal.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
                Divider(color: pal.border, height: 20),
                Row(
                  children: [
                    Icon(Icons.translate_rounded,
                        color: secondaryAccent, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'English • Tamil • Hindi • Japanese • Korean',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: pal.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 36),

          NeuPillButton(
            text: 'Start Live Captions',
            icon: Icons.rocket_launch_rounded,
            onPressed: _completeOnboarding,
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionCard({
    required VerbLivePaletteColors pal,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String category,
    required String description,
    required bool isGranted,
    required String badgeText,
    String? actionText,
    VoidCallback? onAction,
  }) {
    final bool isActionRequired = !isGranted && actionText != null;
    final greenColor =
        pal.isLight ? const Color(0xFF138A36) : AppTheme.tertiaryColor;

    return NeuCard(
      padding: const EdgeInsets.all(16),
      border: Border.all(
        color: isActionRequired
            ? AppTheme.primaryColor.withValues(alpha: 0.35)
            : pal.border,
        width: 1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              NeuRecessed(
                padding: const EdgeInsets.all(8),
                borderRadius: 12,
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: Center(
                    child: Icon(icon, color: iconColor, size: 22),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: pal.onSurface,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      category,
                      style: TextStyle(
                        color: isActionRequired
                            ? AppTheme.primaryColor
                            : pal.textMuted,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isGranted
                      ? greenColor.withValues(alpha: 0.15)
                      : AppTheme.primaryColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isGranted
                        ? greenColor.withValues(alpha: 0.3)
                        : AppTheme.primaryColor.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isGranted
                          ? Icons.check_circle_rounded
                          : Icons.pending_rounded,
                      color: isGranted ? greenColor : AppTheme.primaryColor,
                      size: 14,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      badgeText,
                      style: TextStyle(
                        color: isGranted ? greenColor : AppTheme.primaryColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            description,
            style: TextStyle(
              color: pal.textMuted,
              fontSize: 12,
              height: 1.4,
            ),
          ),
          if (isActionRequired) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 42,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 4,
                  shadowColor: const Color(0x66FB725E),
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                label: Text(
                  actionText,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onPressed: onAction,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
