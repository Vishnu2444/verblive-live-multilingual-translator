import 'package:flutter/material.dart';

import '../core/constants/app_constants.dart';
import '../core/theme/app_theme.dart';
import '../widgets/neu_widgets.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    final secondaryAccent =
        pal.isLight ? const Color(0xFF5E3F9E) : AppTheme.secondaryColor;
    final greenAccent =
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
          'About VerbLive',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            letterSpacing: -0.2,
            color: pal.onSurface,
          ),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          children: [
            // App Hero Logo
            Center(
              child: Column(
                children: [
                  Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      color: Colors.black,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppTheme.primaryColor.withValues(alpha: 0.45),
                        width: 2,
                      ),
                      boxShadow: AppTheme.neuCoralGlow,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Image.asset(
                      'assets/images/logo.png',
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.graphic_eq_rounded,
                        size: 40,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    AppConstants.appName,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      letterSpacing: -0.3,
                      color: pal.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 2),
                    decoration: BoxDecoration(
                      color: pal.surfaceLowest,
                      borderRadius: BorderRadius.circular(9999),
                    ),
                    child: Text(
                      'v${AppConstants.appVersion} • Release Build',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: secondaryAccent,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Text(
                      AppConstants.appDescription,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: pal.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Core Technical Pillars
            NeuCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'CORE CAPABILITIES',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8,
                      color: pal.outline,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildPillarTile(
                    pal: pal,
                    icon: Icons.volume_up_rounded,
                    title: 'Audio Playback Capture',
                    desc: 'Captures playback directly from media apps via Android 10+ AudioPlaybackCaptureConfiguration.',
                  ),
                  Divider(color: pal.border),
                  _buildPillarTile(
                    pal: pal,
                    icon: Icons.picture_in_picture_alt_rounded,
                    title: 'Floating Subtitles HUD',
                    desc: 'Draggable, customizable SYSTEM_ALERT_WINDOW overlay displayed over any streaming video.',
                  ),
                  Divider(color: pal.border),
                  _buildPillarTile(
                    pal: pal,
                    icon: Icons.memory_rounded,
                    title: 'Offline Local Inference',
                    desc: 'Prioritizes local INT8 quantized neural models for speech recognition and translation without mandatory subscriptions.',
                  ),
                  Divider(color: pal.border),
                  _buildPillarTile(
                    pal: pal,
                    icon: Icons.translate_rounded,
                    title: 'Multilingual Coverage',
                    desc: 'Initial coverage for English, Tamil (IndicTrans2), Hindi, Japanese, and Korean.',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Privacy & Architecture Card
            NeuCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'PRIVACY & LICENSES',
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
                    leading: Icon(Icons.lock_rounded, color: greenAccent),
                    title: Text('Zero Cloud Leak in Local Mode',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: pal.onSurface)),
                    subtitle: Text(
                      'Local Mode keeps all speech and translation offline; Hybrid Mode adds cloud neural fallback when needed.',
                      style: TextStyle(fontSize: 11, color: pal.textMuted),
                    ),
                  ),
                  Divider(color: pal.border),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.description_rounded,
                        color: AppTheme.primaryColor),
                    title: Text('Open Source Licenses',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: pal.onSurface)),
                    trailing: Icon(Icons.chevron_right_rounded,
                        color: pal.outline),
                    onTap: () => showLicensePage(
                      context: context,
                      applicationName: AppConstants.appName,
                      applicationVersion: AppConstants.appVersion,
                    ),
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

  Widget _buildPillarTile({
    required VerbLivePaletteColors pal,
    required IconData icon,
    required String title,
    required String desc,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: pal.surfaceLowest,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 16, color: AppTheme.primaryColor),
          ),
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
                const SizedBox(height: 2),
                Text(
                  desc,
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
    );
  }
}
