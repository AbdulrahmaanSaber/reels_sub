import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reels_sub/l10n/app_localizations.dart';
import 'package:reels_sub/models/caption_block.dart';
import 'package:reels_sub/models/reel_project.dart';
import 'package:reels_sub/models/word_token.dart';
import 'package:reels_sub/providers/editor_provider.dart';
import 'package:reels_sub/providers/projects_provider.dart';
import 'package:reels_sub/services/caption_editor_logic.dart';
import 'package:reels_sub/theme/app_theme.dart';
import 'package:reels_sub/widgets/caption_timing_slider.dart';
import 'package:reels_sub/widgets/text_editor_tab.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Caption Timing Logic, Word Timing Integrity & Reset', () {
    final baseBlocks = [
      const CaptionBlock(
        id: 'b0',
        words: [
          WordToken(index: 0, text: 'عرض', start: 0.2, end: 0.8),
          WordToken(index: 1, text: 'البانيه', start: 0.8, end: 1.6),
        ],
      ),
      const CaptionBlock(
        id: 'b1',
        words: [
          WordToken(index: 2, text: 'بـ', start: 2.0, end: 2.4),
          WordToken(index: 3, text: '150', start: 2.4, end: 3.0),
          WordToken(index: 4, text: 'جنيه', start: 3.0, end: 3.8),
        ],
      ),
      const CaptionBlock(
        id: 'b2',
        words: [
          WordToken(index: 5, text: 'النهارده', start: 4.5, end: 5.5),
        ],
      ),
    ];

    test('pure shift translates words identically without distorting durations or touching neighbors', () {
      final shifted = CaptionEditorLogic.updateBlockTiming(
        baseBlocks,
        1,
        2.30,
        4.10,
        videoDurationSeconds: 10.0,
      );

      expect(shifted[0], baseBlocks[0]);
      expect(shifted[2], baseBlocks[2]);
      expect(shifted[1].start, closeTo(2.30, 0.001));
      expect(shifted[1].end, closeTo(4.10, 0.001));
      expect(shifted[1].words[1].start, closeTo(2.70, 0.001));
      expect(shifted[1].words[1].end, closeTo(3.30, 0.001));
      // Snapshots original timing on first edit
      expect(shifted[1].words.first.originalStart, closeTo(2.0, 0.001));
      expect(shifted[1].words.last.originalEnd, closeTo(3.8, 0.001));
      expect(shifted[1].hasManualTimingOverride, isTrue);
    });

    test('start/end resize rescales word events cleanly inside [start, end] and prevents overlap', () {
      final resized = CaptionEditorLogic.updateBlockTiming(
        baseBlocks,
        1,
        1.20, // tries to overlap b0.end (1.60)
        6.00, // tries to overlap b2.start (4.50)
        videoDurationSeconds: 10.0,
      );

      expect(resized[1].start, closeTo(1.60, 0.001));
      expect(resized[1].end, closeTo(4.50, 0.001));
      for (final w in resized[1].words) {
        expect(w.start, greaterThanOrEqualTo(resized[1].start - 0.0001));
        expect(w.end, lessThanOrEqualTo(resized[1].end + 0.0001));
        expect(w.end, greaterThanOrEqualTo(w.start));
      }
    });

    test('resetBlockTiming restores original timings and ReelProject JSON persists them', () {
      final modified = CaptionEditorLogic.updateBlockTiming(
        baseBlocks,
        1,
        2.50,
        4.20,
        videoDurationSeconds: 10.0,
      );
      expect(modified[1].hasManualTimingOverride, isTrue);

      // JSON round-trip retains manual and originalStart/End values
      final proj = ReelProject(
        id: 't1',
        name: 'Timing Test',
        videoPath: '/tmp/v.mp4',
        durationSeconds: 10.0,
        blocks: modified,
        createdAtMs: 1,
        updatedAtMs: 2,
      );
      final restoredProj = ReelProject.fromJson(proj.toJson());
      expect(restoredProj.blocks[1].start, closeTo(2.50, 0.001));
      expect(restoredProj.blocks[1].words.first.originalStart, closeTo(2.0, 0.001));

      final reset = CaptionEditorLogic.resetBlockTiming(
        restoredProj.blocks,
        1,
        videoDurationSeconds: 10.0,
      );
      expect(reset[1].start, closeTo(2.0, 0.001));
      expect(reset[1].end, closeTo(3.8, 0.001));
      expect(reset[1].hasManualTimingOverride, isFalse);
    });

    test('EditorNotifier preview/commit/reset integrates with Undo and Redo', () {
      final container = ProviderContainer(
        overrides: [enableBackgroundInitProvider.overrideWithValue(false)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(editorProvider.notifier);
      notifier.importSrtContent('''
1
00:00:01,000 --> 00:00:03,000
كيلو البانيه بـ 150 جنيه
''');

      notifier.beginTimingAdjustment();
      notifier.previewBlockTiming(0, 1.50, 3.50);
      notifier.commitTimingAdjustment();

      expect(container.read(editorProvider).blocks.first.start, closeTo(1.50, 0.001));
      expect(container.read(editorProvider).canUndo, isTrue);

      notifier.undo();
      expect(container.read(editorProvider).blocks.first.start, closeTo(1.00, 0.001));

      notifier.redo();
      expect(container.read(editorProvider).blocks.first.start, closeTo(1.50, 0.001));

      notifier.resetBlockTiming(0);
      expect(container.read(editorProvider).blocks.first.start, closeTo(1.00, 0.001));
      expect(container.read(editorProvider).blocks.first.end, closeTo(3.00, 0.001));
    });
  });

  group('CaptionTimingSlider Widget & TextEditorTab Integration', () {
    testWidgets(
        'renders dual-handle RangeSlider, timestamps, play/reset actions, and exposes it inside TextEditorTab',
        (tester) async {
      final container = ProviderContainer(
        overrides: [enableBackgroundInitProvider.overrideWithValue(false)],
      );
      addTearDown(container.dispose);

      container.read(editorProvider.notifier).importSrtContent('''
1
00:00:05,200 --> 00:00:07,800
كيلو البانيه بـ 150 جنيه
''');

      final seekHistory = <double>[];
      (double, double)? playedRange;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            locale: const Locale('ar'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: Scaffold(
              body: TextEditorTab(
                onSeekToSeconds: seekHistory.add,
                onPlayBlockRange: (s, e) => playedRange = (s, e),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Accessible directly inside TextEditorTab without Pro Mode switch
      expect(find.byType(CaptionTimingSlider), findsOneWidget);
      expect(find.byType(RangeSlider), findsOneWidget);
      expect(find.textContaining('00:05.20'), findsOneWidget);
      expect(find.textContaining('00:07.80'), findsOneWidget);
      expect(find.textContaining('2.60ث'), findsOneWidget);

      // Tap play caption button
      await tester.tap(find.byIcon(Icons.play_circle_fill_rounded));
      await tester.pump();
      expect(playedRange, isNotNull);
      expect(playedRange!.$1, closeTo(5.20, 0.01));
      expect(playedRange!.$2, closeTo(7.80, 0.01));

      // Tap +50ms start nudge -> updates live timing + seeks video + enables reset
      await tester.tap(find.text('+50ms بداية'));
      await tester.pumpAndSettle();
      expect(
        container.read(editorProvider).blocks.first.start,
        closeTo(5.25, 0.01),
      );
      expect(seekHistory, isNotEmpty);
      expect(seekHistory.last, closeTo(5.25, 0.01));

      // Reset returns to original 00:05.20
      await tester.tap(find.byIcon(Icons.restart_alt));
      await tester.pumpAndSettle();
      expect(
        container.read(editorProvider).blocks.first.start,
        closeTo(5.20, 0.01),
      );
    });
  });
}
