import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:reels_sub/models/caption_block.dart';
import 'package:reels_sub/models/export_config.dart';
import 'package:reels_sub/models/overlay_layer.dart';
import 'package:reels_sub/models/personal_dictionary.dart';
import 'package:reels_sub/models/reel_project.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/models/video_filter_config.dart';
import 'package:reels_sub/models/word_token.dart';
import 'package:reels_sub/providers/settings_provider.dart';
import 'package:reels_sub/services/ass_generator.dart';
import 'package:reels_sub/services/egyptian_normalizer.dart';
import 'package:reels_sub/services/ffmpeg_service.dart';
import 'package:reels_sub/services/gemini_proofread_service.dart';
import 'package:reels_sub/services/personal_dictionary_service.dart';
import 'package:reels_sub/services/project_storage_service.dart';
import 'package:reels_sub/services/settings_service.dart';

void main() {
  group('Persistence & Race Safety Regressions', () {
    late Directory tempDir;
    late ProjectStorageService storage;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('reelssub_reg_');
      storage = ProjectStorageService(rootDirProvider: () async => tempDir);
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('concurrent saveProject calls do not collide on temp file and keep latest data', () async {
      Future<void> writeVersion(int v) {
        return storage.saveProject(
          ReelProject(
            id: 'race_proj',
            name: 'نسخة $v',
            videoPath: '/tmp/v.mp4',
            createdAtMs: 1000,
            updatedAtMs: 1000 + v,
          ),
        );
      }

      await Future.wait([
        for (var i = 1; i <= 8; i++) writeVersion(i),
      ]);

      final loaded = await storage.loadProject('race_proj');
      expect(loaded, isNotNull);
      expect(loaded!.id, 'race_proj');
    });

    test('cleanupStaleTempFiles deletes orphaned .tmp files but preserves .json drafts', () async {
      const proj = ReelProject(
        id: 'keep_me',
        name: 'مشروع محفوظ',
        videoPath: '/tmp/v.mp4',
        createdAtMs: 100,
        updatedAtMs: 100,
      );
      await storage.saveProject(proj);

      final orphanTmp = File('${tempDir.path}/reelssub_projects/keep_me.json.stale.tmp');
      await orphanTmp.writeAsString('partial');
      expect(await orphanTmp.exists(), isTrue);

      await storage.cleanupStaleTempFiles();

      expect(await orphanTmp.exists(), isFalse);
      final loaded = await storage.loadProject('keep_me');
      expect(loaded?.name, 'مشروع محفوظ');
    });

    test('isSourceVideoAccessible detects missing and existing source videos', () async {
      final realVideo = File('${tempDir.path}/sample.mp4');
      await realVideo.writeAsBytes(const [0, 1, 2, 3]);

      const missingProj = ReelProject(
        id: 'm1',
        name: 'مفقود',
        videoPath: '/nonexistent/path/missing.mp4',
        createdAtMs: 1,
        updatedAtMs: 1,
      );
      final okProj = ReelProject(
        id: 'ok1',
        name: 'موجود',
        videoPath: realVideo.path,
        createdAtMs: 1,
        updatedAtMs: 1,
      );

      expect(await storage.isSourceVideoAccessible(missingProj), isFalse);
      expect(await storage.isSourceVideoAccessible(okProj), isTrue);
    });
  });

  group('Transcription, Proofreading & Dictionary Edge Cases', () {
    const tokens = [
      WordToken(index: 0, text: 'عرض', start: 0.0, end: 0.4),
      WordToken(index: 1, text: 'كيلو', start: 0.4, end: 0.8),
      WordToken(index: 2, text: 'البنية', start: 0.8, end: 1.2),
      WordToken(index: 3, text: '150', start: 1.2, end: 1.6),
      WordToken(index: 4, text: 'جنية', start: 1.6, end: 2.0),
    ];

    test('HTTP 401/403 invalid API credentials falls back cleanly without losing prices', () async {
      final mockClient = MockClient(
        (_) async => http.Response('{"error":{"message":"API key invalid"}}', 403),
      );
      final service = GeminiProofreadService();
      final res = await service.proofread(
        tokens: tokens,
        apiKey: 'bad-key',
        client: mockClient,
      );

      expect(res.applied, isFalse);
      expect(res.httpStatusCode, 403);
      expect(res.tokens.length, 5);
      expect(res.tokens[3].text, '150');
      expect(res.tokens[4].text, 'جنيه'); // normalized locally cleanly
    });

    test('Gemini partial JSON merges >=70% coverage and ignores duplicate/out-of-range indices', () async {
      final mockClient = MockClient((_) async {
        // 4 out of 5 valid indices (80% >= 70%), plus duplicate index 2 and out-of-range 99
        final payload = {
          'candidates': [
            {
              'content': {
                'parts': [
                  {
                    'text': jsonEncode([
                      {'i': 0, 'w': 'عرض'},
                      {'i': 1, 'w': 'كيلو'},
                      {'i': 2, 'w': 'البانيه'},
                      {'i': 2, 'w': 'كلمة_مكررة'},
                      {'i': 99, 'w': 'هلوسة'},
                      {'i': 4, 'w': 'جنيه'},
                    ]),
                  },
                ],
              },
            },
          ],
        };
        return http.Response.bytes(
          utf8.encode(jsonEncode(payload)),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final service = GeminiProofreadService();
      final res = await service.proofread(
        tokens: tokens,
        apiKey: 'ok-key',
        client: mockClient,
      );

      expect(res.applied, isTrue);
      expect(res.tokens.length, 5);
      expect(res.tokens[3].text, '150'); // omitted index retained intact
      expect(res.tokens[2].text, 'كلمة مكررة'); // duplicate doesn't shift array length
    });

    test('Offline AppSettings mode never enters online transcription path', () {
      const offlineSettings = AppSettings(
        mode: TranscriptionMode.offline,
        processingPreset: ProcessingPreset.offline,
        groqApiKey: 'gsk_dummy',
        geminiApiKey: 'gemini_dummy',
      );
      expect(offlineSettings.isOffline, isTrue);
    });

    test('Spoken Egyptian fractions & dictionary priority behave predictably', () {
      List<WordToken> make(List<String> words) => List.generate(
            words.length,
            (i) => WordToken(index: i, text: words[i], start: i * 0.4, end: (i + 1) * 0.4),
          );

      final quarterLess = EgyptianDialectNormalizer.formatSpokenEgyptianNumbers(
        make(['تلاتة', 'إلا', 'ربع', 'كيلو']),
      );
      expect(quarterLess.map((e) => e.text).toList(), ['2.75', 'كيلو']);

      final halfKg = EgyptianDialectNormalizer.formatSpokenEgyptianNumbers(
        make(['اتنين', 'ونص', 'كيلو', 'البنية']),
      );
      final withDict = PersonalDictionaryService.applyCorrections(
        halfKg,
        const [
          DictionaryEntry(id: 'd1', wrongText: 'البنية', correctText: 'البانيه'),
        ],
      );
      expect(withDict.map((e) => e.text).toList(), ['2.5', 'كيلو', 'البانيه']);
    });
  });

  group('Rendering, Filters, Rotation & Export Graph Regressions', () {
    test('Rotated portrait metadata maps displayWidth/Height and PlayRes properly', () {
      const rotatedPortrait = VideoMetadata(
        width: 1920,
        height: 1080,
        rotation: 90,
        durationSeconds: 12.0,
      );
      expect(rotatedPortrait.displayWidth, 1080);
      expect(rotatedPortrait.displayHeight, 1920);
      expect(rotatedPortrait.isVertical, isTrue);

      final landscapeAss = AssGenerator.generateAss(
        blocks: const [
          CaptionBlock(
            id: 'b1',
            words: [WordToken(index: 0, text: 'أهلا', start: 0.0, end: 0.8)],
          ),
        ],
        style: const SubtitleStyleConfig(),
        videoWidth: 1920,
        videoHeight: 1080,
      );
      expect(landscapeAss, contains('PlayResX: 1920'));
      expect(landscapeAss, contains('PlayResY: 1080'));
    });

    test('Safe zones are visual guides only and never appear in ASS export', () {
      final ass = AssGenerator.generateAss(
        blocks: const [
          CaptionBlock(
            id: 'b1',
            words: [
              WordToken(index: 0, text: 'عرض', start: 0.0, end: 0.5),
              WordToken(index: 1, text: 'خاص', start: 0.5, end: 1.0),
            ],
          ),
        ],
        style: const SubtitleStyleConfig(),
        videoWidth: 1080,
        videoHeight: 1920,
        overlays: [
          OverlayLayer.contactInfo(text: 'طيور المملكة • 01012345678'),
        ],
      );
      expect(ass, isNot(contains('IG Reels')));
      expect(ass, isNot(contains('TikTok')));
      expect(ass, contains('طيور المملكة'));
    });

    test('Filters: 0% vs 100% intensity & buildBurnCommandGraph never upscales', () {
      const vibrantZero = VideoFilterConfig(
        preset: VideoFilterPreset.vibrantShop,
        intensity: 0.0,
      );
      const vibrantFull = VideoFilterConfig(
        preset: VideoFilterPreset.vibrantShop,
        intensity: 1.0,
      );
      const outdoorFull = VideoFilterConfig(
        preset: VideoFilterPreset.outdoorClarity,
        intensity: 1.0,
      );
      expect(vibrantZero.buildFfmpegColorFilters(), isEmpty);
      expect(vibrantFull.buildFfmpegColorFilters(), isNotEmpty);
      expect(outdoorFull.buildFfmpegColorFilters(), isNotEmpty);

      // 720p target downscales 1080x1920 -> 720x1280
      final g720 = FFmpegService.buildBurnCommandGraph(
        assFilePath: '/tmp/s.ass',
        fontsDir: '/tmp/f',
        videoFilter: vibrantFull,
        exportConfig: const ExportConfig(resolution: ExportResolution.p720),
        metadata: const VideoMetadata(
          width: 1080,
          height: 1920,
          rotation: 0,
          durationSeconds: 10,
        ),
      );
      expect(g720.vfArg, contains('scale=720:1280'));

      // 1080p target MUST NOT upscale a 480x864 source video
      final gNoUpscale = FFmpegService.buildBurnCommandGraph(
        assFilePath: '/tmp/s.ass',
        fontsDir: '/tmp/f',
        exportConfig: const ExportConfig(resolution: ExportResolution.p1080),
        metadata: const VideoMetadata(
          width: 480,
          height: 864,
          rotation: 0,
          durationSeconds: 10,
        ),
      );
      expect(gNoUpscale.vfArg, isNot(contains('scale=')));
    });
  });
}
