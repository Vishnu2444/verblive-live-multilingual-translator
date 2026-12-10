import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../core/theme/app_theme.dart';
import '../models/caption_session.dart';
import '../models/enums.dart';
import '../services/database_service.dart';
import '../widgets/neu_widgets.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  final DatabaseService _db = DatabaseService();
  List<CaptionSession> _sessions = [];
  bool _isLoading = true;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() => _isLoading = true);
    final sessions = await _db.getAllSessions();
    if (mounted) {
      setState(() {
        _sessions = sessions;
        _isLoading = false;
      });
    }
  }

  Future<void> _deleteSession(String id) async {
    await _db.deleteSession(id);
    _loadHistory();
  }

  Future<void> _clearAll() async {
    final pal = AppTheme.paletteOf(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: pal.surfaceContainer,
        title: Text(
          'Clear All History?',
          style: TextStyle(color: pal.onSurface),
        ),
        content: Text(
          'This will permanently delete all saved caption transcripts and session logs.',
          style: TextStyle(color: pal.onSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.errorContainer,
              foregroundColor: Colors.white,
            ),
            child: const Text('Clear All'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _db.clearAllSessions();
      _loadHistory();
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    final greenColor =
        pal.isLight ? const Color(0xFF138A36) : AppTheme.tertiaryColor;
    final secondaryAccent =
        pal.isLight ? const Color(0xFF5E3F9E) : AppTheme.secondaryColor;
    final filtered = _sessions.where((s) {
      if (_searchQuery.isEmpty) return true;
      final matchLang = s.sourceLanguageCode.contains(_searchQuery.toLowerCase()) ||
          s.targetLanguageCode.contains(_searchQuery.toLowerCase());
      final matchText = s.entries.any((e) =>
          e.originalText.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          (e.translatedText?.toLowerCase().contains(_searchQuery.toLowerCase()) ?? false));
      return matchLang || matchText;
    }).toList();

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
        title: Row(
          children: [
            Text(
              'Caption History',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                letterSpacing: -0.2,
                color: pal.onSurface,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: pal.surfaceLowest,
                borderRadius: BorderRadius.circular(9999),
              ),
              child: Text(
                '${_sessions.length} sessions',
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryColor,
                ),
              ),
            ),
          ],
        ),
        actions: [
          if (_sessions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: NeuIconButton(
                icon: Icons.delete_sweep_rounded,
                iconColor: const Color(0xFFE53935),
                tooltip: 'Clear All',
                onPressed: _clearAll,
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // ── Search Tray (Recessed Bay) ──
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: NeuRecessed(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: Row(
                  children: [
                    Icon(Icons.search_rounded, size: 20, color: pal.outline),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        onChanged: (val) => setState(() => _searchQuery = val),
                        style: TextStyle(
                          fontSize: 13,
                          color: pal.onSurface,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Search transcripts, languages, apps...',
                          hintStyle: TextStyle(
                            fontSize: 13,
                            color: pal.outline,
                          ),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                    if (_searchQuery.isNotEmpty)
                      GestureDetector(
                        onTap: () => setState(() => _searchQuery = ''),
                        child: Icon(Icons.close_rounded,
                            size: 16, color: pal.outline),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 4),

            // ── Session Records List ──
            Expanded(
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: AppTheme.primaryColor,
                      ),
                    )
                  : filtered.isEmpty
                      ? _buildEmptyState(pal)
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 4),
                          itemCount: filtered.length,
                          itemBuilder: (context, index) {
                            final session = filtered[index];
                            return _buildSessionCard(
                                session, pal, greenColor, secondaryAccent);
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(VerbLivePaletteColors pal) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 70,
            height: 70,
            decoration: BoxDecoration(
              color: pal.surfaceLowest,
              shape: BoxShape.circle,
              border: Border.all(
                color: pal.border,
              ),
            ),
            child: Icon(
              Icons.history_rounded,
              size: 32,
              color: pal.outline,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'No Caption History',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: pal.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Captions from playback and microphone will appear here.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: pal.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSessionCard(
    CaptionSession session,
    VerbLivePaletteColors pal,
    Color greenColor,
    Color secondaryAccent,
  ) {
    final dateFormat = DateFormat('MMM dd, yyyy • hh:mm a');
    final durationStr =
        '${session.duration.inMinutes}m ${session.duration.inSeconds % 60}s';

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: NeuCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Row: App Source Tag, Accuracy, Actions
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: pal.surfaceLowest,
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        session.audioSource == AudioSource.systemAudio
                            ? Icons.volume_up_rounded
                            : Icons.mic_rounded,
                        size: 13,
                        color: AppTheme.primaryColor,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        session.audioSource == AudioSource.systemAudio
                            ? 'System Audio'
                            : 'Microphone',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: pal.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: greenColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.verified_rounded,
                          size: 12, color: greenColor),
                      const SizedBox(width: 4),
                      Text(
                        '${session.sourceLanguageCode.toUpperCase()} → ${session.targetLanguageCode.toUpperCase()}',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: greenColor,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => _deleteSession(session.id),
                  child: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: pal.outline,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Metadata Row
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  dateFormat.format(session.startTime),
                  style: TextStyle(
                    fontSize: 11,
                    color: pal.textMuted,
                  ),
                ),
                Text(
                  'Duration: $durationStr',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: secondaryAccent,
                  ),
                ),
              ],
            ),
            Divider(color: pal.border, height: 16),

            // Captions Transcript Preview
            if (session.entries.isEmpty)
              Text(
                'No spoken dialogue detected during this session.',
                style: TextStyle(
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                  color: pal.outline,
                ),
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: session.entries.take(3).map((e) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (e.originalText.isNotEmpty)
                          Text(
                            e.originalText,
                            style: TextStyle(
                              fontSize: 11,
                              color: pal.textMuted,
                            ),
                          ),
                        if (e.translatedText != null &&
                            e.translatedText!.isNotEmpty)
                          Text(
                            e.translatedText!,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: pal.onSurface,
                            ),
                          ),
                      ],
                    ),
                  );
                }).toList(),
              ),

            // Bottom Action: Copy Transcript
            if (session.entries.isNotEmpty) ...[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: InkWell(
                  onTap: () {
                    final fullText = session.entries
                        .map((e) =>
                            '${e.originalText}\n${e.translatedText ?? ""}')
                        .join('\n\n');
                    Clipboard.setData(ClipboardData(text: fullText));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Transcript copied to clipboard!'),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  },
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.copy_rounded,
                          size: 13, color: AppTheme.primaryColor),
                      SizedBox(width: 4),
                      Text(
                        'Copy Transcript',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                    ],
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
