import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reels_sub/l10n/app_localizations.dart';
import 'package:reels_sub/main.dart';
import 'package:reels_sub/models/caption_block.dart';
import 'package:reels_sub/models/reel_project.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/models/video_filter_config.dart';
import 'package:reels_sub/models/word_token.dart';
import 'package:reels_sub/providers/editor_provider.dart';
import 'package:reels_sub/providers/projects_provider.dart';
import 'package:reels_sub/screens/editor_screen.dart';
import 'package:reels_sub/theme/app_theme.dart';
import 'package:reels_sub/widgets/export_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _buildTestApp({
  required Widget child,
  Locale locale = const Locale('ar'),
  ProviderContainer? container,
}) {
  final app = MaterialApp(
    theme: AppTheme.lightTheme,
    darkTheme: AppTheme.darkTheme,
    themeMode: ThemeMode.dark,
    locale: locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: child,
  );
  if (container != null) {
    return UncontrolledProviderScope(container: container, child: app);
  }
  return ProviderScope(
    overrides: [enableBackgroundInitProvider.overrideWithValue(false)],
    child: app,
  );
}

Future<void> _pumpFrames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 250));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
      'HomeScreen renders cleanly in Arabic RTL on small 360x640 screen without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [enableBackgroundInitProvider.overrideWithValue(false)],
        child: const ReelsSubApp(),
      ),
    );
    await _pumpFrames(tester);

    expect(find.text('ReelsSub'), findsOneWidget);
    expect(find.text('فيديو جديد'), findsOneWidget);
    expect(find.text('EN'), findsOneWidget);

    // Switch UI language to English via top action button (tests live SettingsNotifier -> ReelsSubApp)
    await tester.tap(find.text('EN'));
    await _pumpFrames(tester);
    expect(find.text('New Video'), findsOneWidget);
  });

  testWidgets(
      'EditorScreen switches Quick Mode (4 tabs) to Pro Mode (6 tabs) keeping edits and presets',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(
      overrides: [enableBackgroundInitProvider.overrideWithValue(false)],
    );
    addTearDown(container.dispose);

    container.read(editorProvider.notifier).loadDemoSubtitles();
    final initialWordCount = container
        .read(editorProvider)
        .blocks
        .fold<int>(0, (sum, b) => sum + b.words.length);
    expect(initialWordCount, greaterThan(0));

    await tester.pumpWidget(
      _buildTestApp(
        container: container,
        child: const EditorScreen(),
      ),
    );
    await _pumpFrames(tester);

    // Quick Mode starts with 4 tabs and no social safe-zone overlays
    expect(find.byType(Tab), findsNWidgets(4));
    expect(find.textContaining('حدود المنصات'), findsNothing);
    expect(find.textContaining('Safe Zone'), findsNothing);

    // Tap commercial template 'عروض الشارع والمحلات' in Templates tab
    expect(find.text('عروض الشارع والمحلات'), findsOneWidget);
    await tester.tap(find.text('عروض الشارع والمحلات'));
    await _pumpFrames(tester);
    final blocksCountAfterTemplate = container.read(editorProvider).blocks.length;
    expect(blocksCountAfterTemplate, greaterThan(0));
    expect(
      container
          .read(editorProvider)
          .blocks
          .fold<int>(0, (sum, b) => sum + b.words.length),
      initialWordCount,
    );
    expect(
      container.read(editorProvider).selectedCommercialTemplateId,
      'street_offers',
    );
    expect(
      container.read(editorProvider).style.font,
      SubtitleFont.lalezar,
    );
    expect(
      container.read(editorProvider).style.textColorArgb,
      0xFFFF7A00,
    );
    expect(
      container.read(editorProvider).videoFilter.preset,
      VideoFilterPreset.vibrantShop,
    );

    // Switch to Filters tab and tap Warm Fresh
    await tester.tap(find.text('الفلاتر'));
    await _pumpFrames(tester);
    await tester.tap(find.text(VideoFilterPreset.warmFresh.labelAr));
    await _pumpFrames(tester);
    expect(
      container.read(editorProvider).videoFilter.preset,
      VideoFilterPreset.warmFresh,
    );

    // Switch Quick Mode -> Pro Mode and confirm 6 tabs & preserved blocks
    await tester.tap(find.text('الوضع الاحترافي'));
    await _pumpFrames(tester);
    expect(find.byType(Tab), findsNWidgets(6));
    expect(container.read(editorProvider).blocks.length, blocksCountAfterTemplate);
    expect(
      container.read(editorProvider).videoFilter.preset,
      VideoFilterPreset.warmFresh,
    );

    // Pro Overlays tab no longer shows removed social safe-zone selector
    await tester.tap(find.text('النصوص واللوجو'));
    await _pumpFrames(tester);
    expect(find.text('حدود المنصات الآمنة'), findsNothing);
    expect(find.text('إنستجرام ريلز'), findsNothing);

    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets(
      'ExportDialog shows resolutions, formats, and unresolved price warning when project is reopened',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(
      overrides: [enableBackgroundInitProvider.overrideWithValue(false)],
    );
    addTearDown(container.dispose);

    // Reopen a saved project with an AI price modification ('150' -> '180')
    const savedProject = ReelProject(
      id: 'proj_review',
      name: 'فراخ الجمعة',
      videoPath: '/tmp/nonexistent.mp4',
      originalAsrTokens: [
        WordToken(index: 0, text: 'كيلو', start: 0.0, end: 0.5),
        WordToken(index: 1, text: 'بـ', start: 0.5, end: 0.8),
        WordToken(index: 2, text: '150', start: 0.8, end: 1.3),
        WordToken(index: 3, text: 'جنيه', start: 1.3, end: 1.8),
      ],
      aiCorrectedTokens: [
        WordToken(index: 0, text: 'كيلو', start: 0.0, end: 0.5),
        WordToken(index: 1, text: 'بـ', start: 0.5, end: 0.8),
        WordToken(index: 2, text: '180', start: 0.8, end: 1.3),
        WordToken(index: 3, text: 'جنيه', start: 1.3, end: 1.8),
      ],
      blocks: [
        CaptionBlock(
          id: 'b1',
          words: [
            WordToken(index: 0, text: 'كيلو', start: 0.0, end: 0.5),
            WordToken(index: 1, text: 'بـ', start: 0.5, end: 0.8),
            WordToken(index: 2, text: '180', start: 0.8, end: 1.3),
            WordToken(index: 3, text: 'جنيه', start: 1.3, end: 1.8),
          ],
        ),
      ],
      createdAtMs: 100,
      updatedAtMs: 200,
    );

    await container.read(editorProvider.notifier).openProject(savedProject);
    expect(container.read(editorProvider).unresolvedHighReviewCount, greaterThan(0));

    await tester.pumpWidget(
      _buildTestApp(
        container: container,
        child: const Scaffold(
          body: ExportDialog(
            fallbackDurationSeconds: 10.0,
            currentPositionSeconds: 0.0,
          ),
        ),
      ),
    );
    await _pumpFrames(tester);

    // Non-blocking warning and export format/resolution options present
    expect(find.textContaining('أسعار أو أرقام'), findsOneWidget);
    expect(find.textContaining('720p'), findsOneWidget);
    expect(find.textContaining('1080p'), findsOneWidget);
    expect(find.textContaining('.SRT'), findsOneWidget);
    expect(find.textContaining('.ASS'), findsOneWidget);
  });
}
