import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reels_sub/l10n/app_localizations.dart';
import 'package:reels_sub/models/transcription_report.dart';
import 'package:reels_sub/providers/editor_provider.dart';

/// Opens a live-updating modal sheet showing Offline/Online progress logs
/// and a Stage 1 (Groq/Whisper) vs Stage 2 (Gemini/Normalizer) comparison.
Future<void> showPipelineInspectorSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF14141E),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (_) => const _PipelineInspectorSheet(),
  );
}

class _PipelineInspectorSheet extends ConsumerWidget {
  const _PipelineInspectorSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(editorProvider);
    final notifier = ref.read(editorProvider.notifier);
    final report = state.transcriptionReport;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      builder: (context, scrollController) {
        return DefaultTabController(
          length: 2,
          child: Column(
            children: [
              const SizedBox(height: 8),
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            report?.modeLabel ?? 'Pipeline Inspector',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            state.isTranscribing
                                ? '${state.transcriptionStage.label(isArabic: context.l10n.isArabic)} (${_fmtElapsed(state.transcriptionElapsedSec)})'
                                : (report != null
                                    ? 'Elapsed: ${_fmtElapsed(state.transcriptionElapsedSec)} • ${report.stage1WordCount} words'
                                    : 'No transcription run recorded yet.'),
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (state.isTranscribing)
                      TextButton.icon(
                        onPressed: notifier.cancelTranscription,
                        icon: const Icon(
                          Icons.stop_circle_outlined,
                          size: 16,
                          color: Colors.redAccent,
                        ),
                        label: Text(
                          context.l10n.stop,
                          style: const TextStyle(color: Colors.redAccent),
                        ),
                      ),
                    IconButton(
                      tooltip: 'Copy all logs',
                      icon: const Icon(Icons.copy, size: 18),
                      onPressed: report == null || report.logs.isEmpty
                          ? null
                          : () {
                              Clipboard.setData(
                                ClipboardData(text: report.logs.join('\n')),
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Pipeline logs copied.'),
                                ),
                              );
                            },
                    ),
                  ],
                ),
              ),
              if (state.isTranscribing)
                LinearProgressIndicator(
                  value: state.transcriptionProgress,
                  minHeight: 3,
                  backgroundColor: Colors.white12,
                ),
              const TabBar(
                tabs: [
                  Tab(text: 'Live Logs'),
                  Tab(text: 'Groq vs Gemini'),
                ],
              ),
              Expanded(
                child: report == null
                    ? const Center(
                        child: Text(
                          'Run Transcribe or Test 5s to view live logs and diffs.',
                          style: TextStyle(color: Colors.white54),
                        ),
                      )
                    : TabBarView(
                        children: [
                          _LogsTab(
                            logs: report.logs,
                            scrollController: scrollController,
                          ),
                          _ComparisonTab(
                            report: report,
                            scrollController: scrollController,
                          ),
                        ],
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  static String _fmtElapsed(int seconds) {
    final mins = seconds ~/ 60;
    final rem = seconds % 60;
    return '${mins.toString().padLeft(2, '0')}:${rem.toString().padLeft(2, '0')}';
  }
}

class _LogsTab extends StatelessWidget {
  const _LogsTab({
    required this.logs,
    required this.scrollController,
  });

  final List<String> logs;
  final ScrollController scrollController;

  @override
  Widget build(BuildContext context) {
    if (logs.isEmpty) {
      return const Center(
        child: Text(
          'Waiting for first log entry...',
          style: TextStyle(color: Colors.white54),
        ),
      );
    }

    return ListView.builder(
      controller: scrollController,
      padding: const EdgeInsets.all(12),
      itemCount: logs.length,
      itemBuilder: (context, index) {
        final line = logs[index];
        Color color = Colors.white70;
        if (line.contains('ERROR') || line.contains('failed')) {
          color = Colors.redAccent;
        } else if (line.contains('429') || line.contains('fallback')) {
          color = Colors.amberAccent;
        } else if (line.contains('Done') ||
            line.contains('Completed') ||
            line.contains('applied') ||
            line.contains('succeeded')) {
          color = const Color(0xFF00E676);
        }

        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: SelectableText(
            line,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 11.5,
              height: 1.35,
              color: color,
            ),
          ),
        );
      },
    );
  }
}

class _ComparisonTab extends StatelessWidget {
  const _ComparisonTab({
    required this.report,
    required this.scrollController,
  });

  final TranscriptionReport report;
  final ScrollController scrollController;

  @override
  Widget build(BuildContext context) {
    return ListView(
      controller: scrollController,
      padding: const EdgeInsets.all(14),
      children: [
        _StageCard(
          title: 'Stage 1: ${report.stage1Engine}',
          outcome: report.stage1Outcome,
          subtitle: report.stage1DurationSec != null
              ? '${report.stage1WordCount} words in ${report.stage1DurationSec!.toStringAsFixed(1)}s'
              : '${report.stage1WordCount} words',
          errorText: report.stage1Error,
          bodyText: report.stage1RawText,
        ),
        const SizedBox(height: 12),
        _StageCard(
          title: 'Stage 2: ${report.stage2Engine}',
          outcome: report.stage2Outcome,
          subtitle: _stage2Subtitle(),
          errorText: report.stage2ErrorDetail,
          bodyText: report.stage2FinalText,
        ),
        if (report.geminiAttempts.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF1B1B28),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Gemini Model Attempts (${report.geminiAttempts.length})',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 6),
                for (final att in report.geminiAttempts)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      att.toLogLine(),
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        color: att.validationPassed
                            ? const Color(0xFF00E676)
                            : Colors.amberAccent,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF1B1B28),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Modified Words (${report.wordDiffs.length})',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 8),
              if (report.wordDiffs.isEmpty)
                const Text(
                  'No words modified between Stage 1 and final output.',
                  style: TextStyle(fontSize: 12, color: Colors.white54),
                )
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: report.wordDiffs.map((diff) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF28204A),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFF7C5CFF)),
                      ),
                      child: Text(
                        '${diff.before} → ${diff.after}',
                        textDirection: TextDirection.rtl,
                        style: const TextStyle(fontSize: 12),
                      ),
                    );
                  }).toList(),
                ),
            ],
          ),
        ),
      ],
    );
  }

  String _stage2Subtitle() {
    final parts = <String>[];
    if (report.stage2HttpCode != null) {
      parts.add('HTTP ${report.stage2HttpCode}');
    }
    if (report.stage2DurationSec != null) {
      parts.add('${report.stage2DurationSec!.toStringAsFixed(1)}s');
    }
    if (report.wordDiffs.isNotEmpty) {
      parts.add('${report.wordDiffs.length} edits');
    }
    return parts.join(' • ');
  }
}

class _StageCard extends StatelessWidget {
  const _StageCard({
    required this.title,
    required this.outcome,
    required this.subtitle,
    this.errorText,
    required this.bodyText,
  });

  final String title;
  final StageOutcome outcome;
  final String subtitle;
  final String? errorText;
  final String bodyText;

  @override
  Widget build(BuildContext context) {
    final (badgeText, badgeColor) = switch (outcome) {
      StageOutcome.success => ('Success', const Color(0xFF00E676)),
      StageOutcome.fallback => ('Fallback', Colors.amberAccent),
      StageOutcome.failed => ('Failed', Colors.redAccent),
      StageOutcome.running => ('Running', const Color(0xFFA78BFA)),
      StageOutcome.skipped => ('Skipped', Colors.white54),
      StageOutcome.pending => ('Pending', Colors.white38),
    };

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1B1B28),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: badgeColor),
                ),
                child: Text(
                  badgeText,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: badgeColor,
                  ),
                ),
              ),
            ],
          ),
          if (subtitle.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 11.5, color: Colors.white60),
            ),
          ],
          if (errorText != null && errorText!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.redAccent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: Colors.redAccent.withValues(alpha: 0.4),
                ),
              ),
              child: SelectableText(
                errorText!,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: Colors.amberAccent,
                ),
              ),
            ),
          ],
          if (bodyText.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF101018),
                borderRadius: BorderRadius.circular(8),
              ),
              child: SelectableText(
                bodyText,
                textDirection: TextDirection.rtl,
                style: const TextStyle(fontSize: 12.5, height: 1.45),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
