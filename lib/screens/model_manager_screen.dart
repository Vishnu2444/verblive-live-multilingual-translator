import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_theme.dart';
import '../services/speech_recognition_service.dart';
import '../widgets/neu_widgets.dart';

/// Represents a downloadable on-device AI model package
class AIModelPackage {
  final String id;
  final String name;
  final String description;
  final String engine;
  final String size;
  final String languages;
  final bool isDownloaded;
  final bool isBuiltIn;
  final bool isDownloading;
  final double progress; // 0.0 to 1.0
  final String? errorMessage;

  const AIModelPackage({
    required this.id,
    required this.name,
    required this.description,
    required this.engine,
    required this.size,
    required this.languages,
    this.isDownloaded = false,
    this.isBuiltIn = false,
    this.isDownloading = false,
    this.progress = 0.0,
    this.errorMessage,
  });

  AIModelPackage copyWith({
    bool? isDownloaded,
    bool? isDownloading,
    double? progress,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AIModelPackage(
      id: id,
      name: name,
      description: description,
      engine: engine,
      size: size,
      languages: languages,
      isDownloaded: isDownloaded ?? this.isDownloaded,
      isBuiltIn: isBuiltIn,
      isDownloading: isDownloading ?? this.isDownloading,
      progress: progress ?? this.progress,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final modelPackagesProvider =
    StateNotifierProvider<ModelPackagesNotifier, List<AIModelPackage>>((ref) {
  return ModelPackagesNotifier();
});

class ModelPackagesNotifier extends StateNotifier<List<AIModelPackage>> {
  StreamSubscription<Map<String, dynamic>>? _progressSub;
  StreamSubscription<Map<String, dynamic>>? _statusSub;
  final Map<String, String> _lastErrors = {};

  ModelPackagesNotifier()
      : super([
          const AIModelPackage(
            id: 'moonshine_tiny_en',
            name: 'Moonshine Tiny EN v2 (INT8 • Built-in)',
            description: 'Compact quantized transformer for offline English playback with GTCRN denoising, neural VAD, & native punctuation.',
            engine: 'Sherpa-ONNX • Moonshine Tiny EN',
            size: '42 MB',
            languages: 'English (All Accents) • Built-in',
            isDownloaded: true,
            isBuiltIn: true,
            progress: 1.0,
          ),
          const AIModelPackage(
            id: 'parakeet_110m_en',
            name: 'Parakeet TDT-CTC 110M EN (INT8)',
            description: 'High-precision NeMo FastConformer CTC for English playback with GTCRN denoising, neural VAD, & native punctuation.',
            engine: 'Sherpa-ONNX • Parakeet 110M',
            size: '132 MB',
            languages: 'English (Optional Upgrade)',
            isDownloaded: false,
            isBuiltIn: false,
            progress: 0.0,
          ),
          const AIModelPackage(
            id: 'parakeet_06b_v3',
            name: 'Parakeet TDT 0.6B v3 (Trending SOTA)',
            description: 'NVIDIA flagship FastConformer-TDT 0.6B multilingual transformer with native punctuation & top media accuracy.',
            engine: 'NVIDIA • Parakeet TDT v3',
            size: '640 MB',
            languages: '25+ Languages + Ultra-Accurate Media English',
            isDownloaded: false,
            progress: 0.0,
          ),
          const AIModelPackage(
            id: 'parakeet_06b_en',
            name: 'Parakeet TDT 0.6B v2 EN (#1 Leaderboard)',
            description: 'Top-ranked Open ASR Leaderboard English transformer for fast movies, podcasts, and noisy dialogue.',
            engine: 'NVIDIA • Parakeet TDT v2',
            size: '631 MB',
            languages: 'English (Highest Accuracy)',
            isDownloaded: false,
            progress: 0.0,
          ),
          const AIModelPackage(
            id: 'sense_voice_multi',
            name: 'SenseVoice Small Multilingual (INT8)',
            description: 'Alibaba FunAudioLLM non-autoregressive ASR — 15x faster than Whisper with inverse text normalization.',
            engine: 'FunAudioLLM • SenseVoice',
            size: '227 MB',
            languages: 'English, Japanese, Korean, Cantonese, Mandarin',
            isDownloaded: false,
            progress: 0.0,
          ),
          const AIModelPackage(
            id: 'moonshine_base_en',
            name: 'Moonshine Base EN v2 (INT8)',
            description: 'Alternative offline quantized English transformer for movies, rapid podcasts, and accents.',
            engine: 'Sherpa-ONNX • Moonshine Base',
            size: '135 MB',
            languages: 'English (Optional)',
            isDownloaded: false,
            progress: 0.0,
          ),
          const AIModelPackage(
            id: 'whisper_small_multi',
            name: 'Whisper Small Multilingual (INT8)',
            description: 'High-capacity OpenAI Whisper INT8 acoustic model boosting noisy Indic, Japanese, Korean & English accuracy.',
            engine: 'OpenAI • Whisper Small INT8',
            size: '358 MB',
            languages: 'TA, HI, TE, KN, JA, KO, EN (High Accuracy)',
            isDownloaded: false,
            progress: 0.0,
          ),
          const AIModelPackage(
            id: 'moonshine_base_ja',
            name: 'Moonshine Base Japanese v2 (INT8)',
            description: 'Upgraded 2026 Base Japanese transformer with richer kanji/kana precision for anime, streams & dramas.',
            engine: 'UsefulSensors • Moonshine Base JA',
            size: '135 MB',
            languages: 'Japanese (日本語 • High Accuracy)',
            isDownloaded: false,
            progress: 0.0,
          ),
          const AIModelPackage(
            id: 'dolphin_multi_indic',
            name: 'Dolphin Multi-Lang CTC (INT8)',
            description: 'Dedicated Asian & Indic playback ASR for Hindi, Tamil, Telugu, Japanese, and Korean media.',
            engine: 'Sherpa-ONNX • Dolphin CTC',
            size: '77 MB',
            languages: 'Hindi, Tamil, Telugu, JA, KO',
            isDownloaded: false,
            progress: 0.0,
          ),
          const AIModelPackage(
            id: 'moonshine_tiny_ja',
            name: 'Moonshine Tiny Japanese v2',
            description: 'Low-latency quantized transformer with native kanji/kana & punctuation for anime and streams.',
            engine: 'Sherpa-ONNX • Moonshine v2 JA',
            size: '46 MB',
            languages: 'Japanese (日本語)',
            isDownloaded: false,
            progress: 0.0,
          ),
          const AIModelPackage(
            id: 'moonshine_tiny_ko',
            name: 'Moonshine Tiny Korean v2',
            description: 'Low-latency quantized transformer with native Hangul & punctuation for Korean media.',
            engine: 'Sherpa-ONNX • Moonshine v2 KO',
            size: '47 MB',
            languages: 'Korean (한국어)',
            isDownloaded: false,
            progress: 0.0,
          ),
          const AIModelPackage(
            id: 'omnilingual_300m',
            name: 'Omnilingual ASR 300M (INT8)',
            description: 'Meta 1,600-language neural CTC pack including Kannada, Tamil, Telugu, Hindi, Japanese, and Korean.',
            engine: 'Sherpa-ONNX • Omnilingual CTC',
            size: '279 MB',
            languages: 'Kannada, Tamil, Telugu, Hindi, JA, KO, EN',
            isDownloaded: false,
            progress: 0.0,
          ),
          const AIModelPackage(
            id: 'whisper_tiny_multi',
            name: 'Whisper Tiny Language Guard (INT8)',
            description: 'Acoustic Spoken Language Identification firewall & 99-language Auto-Detect recognizer.',
            engine: 'Sherpa-ONNX • Whisper Tiny',
            size: '103 MB',
            languages: 'All 7 Languages + Acoustic Language Guard',
            isDownloaded: false,
            progress: 0.0,
          ),
          const AIModelPackage(
            id: 'whisper_base_multi',
            name: 'Whisper Base Multilingual (INT8)',
            description: 'Higher-accuracy quantized Whisper INT8 ASR across all 7 languages for mobile playback.',
            engine: 'Sherpa-ONNX • Whisper Base INT8',
            size: '153 MB',
            languages: 'EN, TA, HI, TE, KN, JA, KO (Higher Accuracy)',
            isDownloaded: false,
            progress: 0.0,
          ),
        ]) {
    _progressSub = SpeechRecognitionService.shared.downloadProgressStream.listen((evt) {
      if (!mounted) return;
      final id = evt['modelId'] as String?;
      final p = (evt['progress'] as num?)?.toDouble() ?? 0.0;
      final err = evt['error'] as String?;
      if (id != null) {
        if (err != null && err.isNotEmpty) {
          _lastErrors[id] = err;
        }
        state = state.map((m) {
          if (m.id == id) {
            if (err != null && err.isNotEmpty) {
              return m.copyWith(
                progress: 0.0,
                isDownloaded: false,
                isDownloading: false,
                errorMessage: err,
              );
            }
            final done = p >= 1.0;
            return m.copyWith(
              progress: p,
              isDownloaded: done,
              isDownloading: !done && p > 0.0,
              clearError: true,
            );
          }
          return m;
        }).toList();
      }
    });
    _statusSub = SpeechRecognitionService.shared.modelStatusStream.listen((evt) {
      if (!mounted) return;
      final status = evt['status'] as String?;
      final id = evt['modelId'] as String?;
      final message = evt['message'] as String?;
      if (id != null && status == 'error' && message != null && message.isNotEmpty) {
        _lastErrors[id] = message;
        state = state.map((m) {
          if (m.id == id) {
            return m.copyWith(
              isDownloading: false,
              isDownloaded: false,
              progress: 0.0,
              errorMessage: message,
            );
          }
          return m;
        }).toList();
      }
    });
    syncInstalledModels();
  }

  Future<void> syncInstalledModels() async {
    final installed = await SpeechRecognitionService.shared.getDownloadedModels();
    if (!mounted) return;
    state = state.map((m) {
      final isInstalled = m.isBuiltIn || installed.contains(m.id);
      return m.copyWith(
        isDownloaded: isInstalled,
        isDownloading: isInstalled ? false : m.isDownloading,
        progress: isInstalled ? 1.0 : m.progress,
        clearError: isInstalled,
      );
    }).toList();
  }

  /// Starts downloading [id]. Returns `null` on success or a user-facing error message.
  Future<String?> startDownload(String id) async {
    if (!mounted) return null;
    final current = state.where((m) => m.id == id).firstOrNull;
    if (current == null || current.isDownloading) return null;

    _lastErrors.remove(id);
    state = state
        .map((m) => m.id == id
            ? m.copyWith(progress: 0.02, isDownloading: true, clearError: true)
            : m)
        .toList();

    final ok = await SpeechRecognitionService.shared.installSherpaModel(id);
    if (!mounted) return null;
    if (ok) {
      _lastErrors.remove(id);
      state = state
          .map((m) => m.id == id
              ? m.copyWith(
                  isDownloaded: true,
                  isDownloading: false,
                  progress: 1.0,
                  clearError: true,
                )
              : m)
          .toList();
      return null;
    } else {
      final errorMsg = _lastErrors[id] ??
          'Download failed. Check your internet connection or storage space and retry.';
      state = state
          .map((m) => m.id == id
              ? m.copyWith(
                  isDownloaded: false,
                  isDownloading: false,
                  progress: 0.0,
                  errorMessage: errorMsg,
                )
              : m)
          .toList();
      return errorMsg;
    }
  }

  Future<void> deleteModel(String id) async {
    if (id == 'moonshine_tiny_en') return;
    final ok = await SpeechRecognitionService.shared.deleteSherpaModel(id);
    if (!mounted) return;
    if (ok) {
      _lastErrors.remove(id);
      state = state
          .map((m) => m.id == id
              ? m.copyWith(
                  isDownloaded: false,
                  isDownloading: false,
                  progress: 0.0,
                  clearError: true,
                )
              : m)
          .toList();
    }
  }

  @override
  void dispose() {
    _progressSub?.cancel();
    _statusSub?.cancel();
    super.dispose();
  }
}

class ModelManagerScreen extends ConsumerWidget {
  const ModelManagerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final models = ref.watch(modelPackagesProvider);
    final pal = AppTheme.paletteOf(context);
    final secondaryAccent =
        pal.isLight ? const Color(0xFF5E3F9E) : AppTheme.secondaryColor;
    final readyColor =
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
          'AI Model Manager',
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
            // Status Header
            Container(
              decoration: BoxDecoration(
                color: pal.surfaceContainer,
                borderRadius: BorderRadius.circular(20),
                border: const Border(
                  left: BorderSide(color: AppTheme.primaryColor, width: 4),
                ),
                boxShadow: pal.convexShadow,
              ),
              padding: const EdgeInsets.all(16),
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
                      Icons.memory_rounded,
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
                          'Zero Cloud Dependency',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: pal.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Downloaded neural weights run entirely on your CPU without sending data to servers.',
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

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Text(
                'INSTALLED & AVAILABLE PACKAGES',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                  color: pal.outline,
                ),
              ),
            ),
            const SizedBox(height: 8),

            ...models.map((model) => _buildModelCard(
                context, ref, model, pal, secondaryAccent, readyColor)),

            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildModelCard(
    BuildContext context,
    WidgetRef ref,
    AIModelPackage model,
    VerbLivePaletteColors pal,
    Color secondaryAccent,
    Color readyColor,
  ) {
    final notifier = ref.read(modelPackagesProvider.notifier);

    Future<void> triggerDownload() async {
      final err = await notifier.startDownload(model.id);
      if (err != null && context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(err),
              backgroundColor: const Color(0xFFB71C1C),
              action: SnackBarAction(
                label: 'Retry',
                textColor: Colors.white,
                onPressed: triggerDownload,
              ),
            ),
          );
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: NeuCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: pal.surfaceLowest,
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: Text(
                    model.engine,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: secondaryAccent,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: model.isDownloaded
                        ? readyColor.withValues(alpha: 0.15)
                        : pal.surfaceLowest,
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        model.isDownloaded
                            ? Icons.check_circle_rounded
                            : Icons.cloud_download_rounded,
                        size: 11,
                        color: model.isDownloaded ? readyColor : pal.outline,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        model.isDownloaded ? 'Ready Offline' : model.size,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: model.isDownloaded ? readyColor : pal.outline,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                if (model.isDownloaded && !model.isBuiltIn)
                  GestureDetector(
                    onTap: () => notifier.deleteModel(model.id),
                    child: Icon(
                      Icons.delete_outline_rounded,
                      size: 18,
                      color: pal.outline,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              model.name,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: pal.onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              model.description,
              style: TextStyle(
                fontSize: 12,
                color: pal.textMuted,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.translate_rounded,
                    size: 13, color: AppTheme.primaryColor),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    model.languages,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: pal.onSurfaceVariant,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),

            if (model.errorMessage != null && !model.isDownloading) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0x1EE53935),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0x55E53935)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline_rounded,
                        size: 16, color: Color(0xFFEF5350)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        model.errorMessage!,
                        style: TextStyle(
                          fontSize: 11,
                          color: pal.isLight
                              ? const Color(0xFFB71C1C)
                              : const Color(0xFFFFB4AB),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (model.isDownloading) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(9999),
                child: LinearProgressIndicator(
                  value: model.progress.clamp(0.02, 1.0),
                  backgroundColor: pal.surfaceLowest,
                  valueColor: const AlwaysStoppedAnimation<Color>(
                      AppTheme.primaryColor),
                  minHeight: 6,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    model.progress >= 0.90
                        ? 'Verifying & installing neural weights...'
                        : 'Downloading neural weights...',
                    style: TextStyle(fontSize: 10, color: pal.textMuted),
                  ),
                  Text(
                    '${(model.progress * 100).round()}%',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                ],
              ),
            ],

            if (!model.isDownloaded && !model.isDownloading) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton.icon(
                  onPressed: triggerDownload,
                  icon: Icon(
                    model.errorMessage != null
                        ? Icons.refresh_rounded
                        : Icons.download_rounded,
                    size: 16,
                  ),
                  label: Text(
                    model.errorMessage != null
                        ? 'Retry (${model.size})'
                        : 'Download (${model.size})',
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryColor,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 8),
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

