import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:reels_sub/models/brand_kit.dart';
import 'package:reels_sub/models/caption_block.dart';
import 'package:reels_sub/models/commercial_template.dart';
import 'package:reels_sub/models/export_config.dart';
import 'package:reels_sub/models/overlay_layer.dart';
import 'package:reels_sub/models/personal_dictionary.dart';
import 'package:reels_sub/models/reel_project.dart';
import 'package:reels_sub/models/review_item.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/models/video_filter_config.dart';
import 'package:reels_sub/models/word_token.dart';
import 'package:reels_sub/services/editor_history.dart';
import 'package:reels_sub/services/ffmpeg_service.dart';
import 'package:reels_sub/services/personal_dictionary_service.dart';
import 'package:reels_sub/services/project_storage_service.dart';
import 'package:reels_sub/services/smart_review_service.dart';

void main() {
  group('ReelProject & ProjectStorageService Persistence', () {
    late Directory tempDir;
    late ProjectStorageService storage;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('reelssub_proj_test_');
      storage = ProjectStorageService(rootDirProvider: () async => tempDir);
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('ReelProject round-trips JSON and migrates v0 schema', () {
      const proj = ReelProject(
        id: 'proj_1',
        name: 'عروض الطيور',
        videoPath: '/storage/emulated/0/Movies/reel.mp4',
        videoWidth: 1080,
        videoHeight: 1920,
        durationSeconds: 18.5,
        blocks: [
          CaptionBlock(
            id: 'b1',
            words: [
              WordToken(index: 0, text: '150', start: 0.0, end: 0.6),
              WordToken(index: 1, text: 'جنيه', start: 0.6, end: 1.2),
            ],
          ),
        ],
        style: SubtitleStyleConfig(marginV: 410),
        videoFilter: VideoFilterConfig(
          preset: VideoFilterPreset.vibrantShop,
          intensity: 0.75,
        ),
        brandKitId: 'kit_1',
        createdAtMs: 1000,
        updatedAtMs: 2000,
      );

      final roundTripped = ReelProject.fromJson(proj.toJson());
      expect(roundTripped.id, 'proj_1');
      expect(roundTripped.name, 'عروض الطيور');
      expect(roundTripped.blocks.length, 1);
      expect(roundTripped.blocks.first.editableText, '150 جنيه');
      expect(roundTripped.videoFilter.preset, VideoFilterPreset.vibrantShop);
      expect(roundTripped.brandKitId, 'kit_1');

      final migrated = ReelProject.migrateJson({
        'id': 'legacy_0',
        'name': 'قديم',
        'videoPath': '/tmp/old.mp4',
        'createdAtMs': 500,
      });
      expect(migrated['schemaVersion'], ReelProject.currentSchemaVersion);
      expect(migrated['updatedAtMs'], 500);
    });

    test('ProjectStorageService saves, lists, renames, duplicates, and deletes projects', () async {
      const p1 = ReelProject(
        id: 'p1',
        name: 'فيديو الفراخ',
        videoPath: '/tmp/v1.mp4',
        createdAtMs: 100,
        updatedAtMs: 100,
      );
      const p2 = ReelProject(
        id: 'p2',
        name: 'فيديو البط',
        videoPath: '/tmp/v2.mp4',
        createdAtMs: 200,
        updatedAtMs: 300,
      );

      await storage.saveProject(p1);
      await storage.saveProject(p2);

      final list = await storage.listProjects();
      expect(list.map((p) => p.id).toList(), ['p2', 'p1']); // newest first

      final renamed = await storage.renameProject('p1', 'عروض الجمعة');
      expect(renamed?.name, 'عروض الجمعة');

      final dup = await storage.duplicateProject('p1', copySuffix: '(نسخة)');
      expect(dup, isNotNull);
      expect(dup!.id, isNot('p1'));
      expect(dup.name, contains('عروض الجمعة'));

      await storage.deleteProject('p2');
      final afterDelete = await storage.listProjects();
      expect(afterDelete.map((p) => p.id).toSet(), {'p1', dup.id});

      // Legacy project JSON containing removed safeZonePlatform deserializes safely.
      final legacyJson = p1.toJson()..['safeZonePlatform'] = 'instagramReels';
      final migratedLegacy = ReelProject.fromJson(legacyJson);
      expect(migratedLegacy.id, 'p1');
      expect(migratedLegacy.name, 'فيديو الفراخ');
    });
  });

  group('EditorHistory Undo & Redo', () {
    test('records snapshots, deduplicates, supports undo/redo, and bounds maxDepth', () {
      final history = EditorHistory(maxDepth: 2);
      const s1 = EditorSnapshot(
        blocks: [],
        style: SubtitleStyleConfig(fontSize: 80),
        videoFilter: VideoFilterConfig(),
        overlays: [],
      );
      const s2 = EditorSnapshot(
        blocks: [],
        style: SubtitleStyleConfig(fontSize: 90),
        videoFilter: VideoFilterConfig(),
        overlays: [],
      );
      const s3 = EditorSnapshot(
        blocks: [],
        style: SubtitleStyleConfig(fontSize: 100),
        videoFilter: VideoFilterConfig(),
        overlays: [],
      );
      const current = EditorSnapshot(
        blocks: [],
        style: SubtitleStyleConfig(fontSize: 110),
        videoFilter: VideoFilterConfig(),
        overlays: [],
      );

      history.pushUndo(s1);
      history.pushUndo(s1); // deduped
      history.pushUndo(s2);
      history.pushUndo(s3); // evicts s1 due to maxDepth = 2

      expect(history.canUndo, isTrue);
      final undone1 = history.undo(current);
      expect(undone1?.style.fontSize, 100);
      final undone2 = history.undo(undone1!);
      expect(undone2?.style.fontSize, 90);
      expect(history.canUndo, isFalse);

      expect(history.canRedo, isTrue);
      final redone = history.redo(undone2!);
      expect(redone?.style.fontSize, 100);
    });
  });

  group('PersonalDictionaryService & SmartReviewService', () {
    test('PersonalDictionaryService applies whole-word and multi-word rules safely', () {
      const tokens = [
        WordToken(index: 0, text: 'البنية', start: 0.0, end: 0.4),
        WordToken(index: 1, text: 'في', start: 0.4, end: 0.6),
        WordToken(index: 2, text: 'طيور', start: 0.6, end: 1.0),
        WordToken(index: 3, text: 'المملكه', start: 1.0, end: 1.5),
        WordToken(index: 4, text: 'البنيةالأساسية', start: 1.5, end: 2.0),
      ];
      const entries = [
        DictionaryEntry(id: 'd1', wrongText: 'البنية', correctText: 'البانيه'),
        DictionaryEntry(
          id: 'd2',
          wrongText: 'طيور المملكه',
          correctText: 'طيور المملكة',
        ),
        DictionaryEntry(
          id: 'd3',
          wrongText: 'في',
          correctText: 'DISABLED',
          isEnabled: false,
        ),
      ];

      final result = PersonalDictionaryService.applyCorrections(tokens, entries);
      expect(result[0].text, 'البانيه');
      expect(result[1].text, 'في'); // disabled rule ignored
      expect(result[3].text, 'المملكة');
      expect(result[4].text, 'البنيةالأساسية'); // partial substring untouched
    });

    test('SmartReviewService flags suspicious price edits with high severity and preserves real confidence', () {
      const originalAsr = [
        WordToken(index: 0, text: 'بـ', start: 0.0, end: 0.3),
        WordToken(index: 1, text: '150', start: 0.3, end: 0.8),
        WordToken(index: 2, text: 'جنيه', start: 0.8, end: 1.2),
      ];
      const aiCorrected = [
        WordToken(index: 0, text: 'بـ', start: 0.0, end: 0.3),
        WordToken(index: 1, text: '180', start: 0.3, end: 0.8),
        WordToken(index: 2, text: 'جنيه', start: 0.8, end: 1.2),
      ];
      final blocks = [
        const CaptionBlock(id: 'b1', words: aiCorrected),
      ];

      final queue = SmartReviewService.buildReviewQueue(
        originalAsrTokens: originalAsr,
        aiCorrectedTokens: aiCorrected,
        blocks: blocks,
      );

      expect(queue, isNotEmpty);
      expect(queue.first.severity, ReviewSeverity.high);
      expect(queue.first.reason, ReviewReason.priceOrNumberChange);
      expect(queue.first.isModelConfidence, isFalse);
      expect(queue.first.modelConfidenceValue, isNull); // never fabricated
    });
  });

  group('BrandKit, CommercialTemplate, Filters & FFmpeg Graph', () {
    test('BrandKit formats contact line and round-trips JSON', () {
      const kit = BrandKit(
        id: 'k_poultry',
        name: 'طيور المملكة',
        whatsapp: '01012345678',
        ctaText: 'التوصيل مجاني',
        vocabulary: ['البانيه', 'أوراك الفراخ'],
      );
      expect(kit.formattedContactLine, contains('طيور المملكة'));
      expect(kit.formattedContactLine, contains('واتساب: 01012345678'));
      expect(BrandKit.fromJson(kit.toJson()).vocabulary, ['البانيه', 'أوراك الفراخ']);
    });

    test('CommercialTemplate applies caption preset & VideoFilterConfig respects 0% intensity', () {
      final streetOffers = CommercialTemplate.fromId('street_offers');
      expect(streetOffers, isNotNull);
      final styled = streetOffers!.applyToStyle(const SubtitleStyleConfig());
      expect(styled.font, SubtitleFont.lalezar);
      expect(styled.textColorArgb, 0xFFFF7A00);
      expect(styled.enableRotation, isTrue);

      const zeroFilter = VideoFilterConfig(
        preset: VideoFilterPreset.vibrantShop,
        intensity: 0.0,
      );
      expect(zeroFilter.isIdentity, isTrue);
      expect(zeroFilter.buildFfmpegColorFilters(), isEmpty);
    });

    test('FFmpegService.buildBurnCommandGraph applies color filters before logo and libass last', () {
      final graph = FFmpegService.buildBurnCommandGraph(
        assFilePath: '/tmp/sub.ass',
        fontsDir: '/tmp/fonts',
        videoFilter: const VideoFilterConfig(
          preset: VideoFilterPreset.warmFresh,
          intensity: 0.9,
        ),
        logoOverlays: [
          OverlayLayer.logoWatermark(imagePath: '/tmp/logo.png'),
        ],
        exportConfig: const ExportConfig(resolution: ExportResolution.p1080),
        metadata: const VideoMetadata(
          width: 1080,
          height: 1920,
          rotation: 0,
          durationSeconds: 15.0,
        ),
      );

      expect(graph.extraInputs, ['-i', '/tmp/logo.png']);
      expect(graph.filterComplexArg, isNotNull);
      final fc = graph.filterComplexArg!;
      final warmIdx = fc.indexOf('colorbalance=');
      final overlayIdx = fc.indexOf('overlay=');
      final assIdx = fc.indexOf('ass=');
      expect(warmIdx, greaterThanOrEqualTo(0));
      expect(overlayIdx, greaterThan(warmIdx));
      expect(assIdx, greaterThan(overlayIdx));
    });

    test('FFmpegService.parseSilenceDetectLogs parses pauses cleanly', () {
      const sampleLogs = '''
[silencedetect @ 0x1] silence_start: 1.250
[silencedetect @ 0x1] silence_end: 2.100 | silence_duration: 0.850
[silencedetect @ 0x1] silence_start: 5.000
[silencedetect @ 0x1] silence_end: 5.900 | silence_duration: 0.900
''';
      final pauses = FFmpegService.parseSilenceDetectLogs(sampleLogs);
      expect(pauses.length, 2);
      expect(pauses.first.start, closeTo(1.25, 0.001));
      expect(pauses.first.end, closeTo(2.10, 0.001));
      expect(pauses.first.duration, closeTo(0.85, 0.001));
    });
  });
}
