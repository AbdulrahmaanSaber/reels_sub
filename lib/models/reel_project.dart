import 'package:flutter/foundation.dart';
import 'package:reels_sub/models/caption_block.dart';
import 'package:reels_sub/models/export_config.dart';
import 'package:reels_sub/models/overlay_layer.dart';
import 'package:reels_sub/models/safe_zone_config.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/models/video_filter_config.dart';
import 'package:reels_sub/models/word_token.dart';
import 'package:reels_sub/services/ffmpeg_service.dart';

/// Versioned durable project record enabling drafts, crash recovery, recent
/// history, and re-export without re-transcription.
@immutable
class ReelProject {
  static const int currentSchemaVersion = 1;

  const ReelProject({
    this.schemaVersion = currentSchemaVersion,
    required this.id,
    required this.name,
    required this.videoPath,
    this.thumbnailPath,
    this.videoWidth = 1080,
    this.videoHeight = 1920,
    this.videoRotation = 0,
    this.durationSeconds = 0.0,
    this.originalAsrTokens = const [],
    this.aiCorrectedTokens = const [],
    this.blocks = const [],
    this.style = const SubtitleStyleConfig(),
    this.videoFilter = const VideoFilterConfig(),
    this.overlays = const [],
    this.brandKitId,
    this.selectedCommercialTemplateId,
    this.exportConfig = const ExportConfig(),
    this.safeZonePlatform = SafeZonePlatform.none,
    this.lastExportedPath,
    this.exportCount = 0,
    required this.createdAtMs,
    required this.updatedAtMs,
  });

  final int schemaVersion;
  final String id;
  final String name;
  final String videoPath;
  final String? thumbnailPath;
  final int videoWidth;
  final int videoHeight;
  final int videoRotation;
  final double durationSeconds;
  final List<WordToken> originalAsrTokens;
  final List<WordToken> aiCorrectedTokens;
  final List<CaptionBlock> blocks;
  final SubtitleStyleConfig style;
  final VideoFilterConfig videoFilter;
  final List<OverlayLayer> overlays;
  final String? brandKitId;
  final String? selectedCommercialTemplateId;
  final ExportConfig exportConfig;
  final SafeZonePlatform safeZonePlatform;
  final String? lastExportedPath;
  final int exportCount;
  final int createdAtMs;
  final int updatedAtMs;

  bool get isExported => exportCount > 0 || lastExportedPath != null;

  VideoMetadata get videoMetadata => VideoMetadata(
        width: videoWidth,
        height: videoHeight,
        rotation: videoRotation,
        durationSeconds: durationSeconds,
      );

  ReelProject copyWith({
    String? id,
    String? name,
    String? videoPath,
    String? thumbnailPath,
    bool clearThumbnailPath = false,
    int? videoWidth,
    int? videoHeight,
    int? videoRotation,
    double? durationSeconds,
    List<WordToken>? originalAsrTokens,
    List<WordToken>? aiCorrectedTokens,
    List<CaptionBlock>? blocks,
    SubtitleStyleConfig? style,
    VideoFilterConfig? videoFilter,
    List<OverlayLayer>? overlays,
    String? brandKitId,
    bool clearBrandKitId = false,
    String? selectedCommercialTemplateId,
    bool clearCommercialTemplateId = false,
    ExportConfig? exportConfig,
    SafeZonePlatform? safeZonePlatform,
    String? lastExportedPath,
    int? exportCount,
    int? createdAtMs,
    int? updatedAtMs,
  }) {
    return ReelProject(
      schemaVersion: schemaVersion,
      id: id ?? this.id,
      name: name ?? this.name,
      videoPath: videoPath ?? this.videoPath,
      thumbnailPath:
          clearThumbnailPath ? null : (thumbnailPath ?? this.thumbnailPath),
      videoWidth: videoWidth ?? this.videoWidth,
      videoHeight: videoHeight ?? this.videoHeight,
      videoRotation: videoRotation ?? this.videoRotation,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      originalAsrTokens: originalAsrTokens ?? this.originalAsrTokens,
      aiCorrectedTokens: aiCorrectedTokens ?? this.aiCorrectedTokens,
      blocks: blocks ?? this.blocks,
      style: style ?? this.style,
      videoFilter: videoFilter ?? this.videoFilter,
      overlays: overlays ?? this.overlays,
      brandKitId: clearBrandKitId ? null : (brandKitId ?? this.brandKitId),
      selectedCommercialTemplateId: clearCommercialTemplateId
          ? null
          : (selectedCommercialTemplateId ?? this.selectedCommercialTemplateId),
      exportConfig: exportConfig ?? this.exportConfig,
      safeZonePlatform: safeZonePlatform ?? this.safeZonePlatform,
      lastExportedPath: lastExportedPath ?? this.lastExportedPath,
      exportCount: exportCount ?? this.exportCount,
      createdAtMs: createdAtMs ?? this.createdAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'schemaVersion': schemaVersion,
      'id': id,
      'name': name,
      'videoPath': videoPath,
      if (thumbnailPath != null) 'thumbnailPath': thumbnailPath,
      'videoWidth': videoWidth,
      'videoHeight': videoHeight,
      'videoRotation': videoRotation,
      'durationSeconds': durationSeconds,
      'originalAsrTokens':
          originalAsrTokens.map((t) => t.toJson()).toList(growable: false),
      'aiCorrectedTokens':
          aiCorrectedTokens.map((t) => t.toJson()).toList(growable: false),
      'blocks': blocks.map((b) => b.toJson()).toList(growable: false),
      'style': style.toJson(),
      'videoFilter': videoFilter.toJson(),
      'overlays': overlays.map((o) => o.toJson()).toList(growable: false),
      if (brandKitId != null) 'brandKitId': brandKitId,
      if (selectedCommercialTemplateId != null)
        'selectedCommercialTemplateId': selectedCommercialTemplateId,
      'exportConfig': exportConfig.toJson(),
      'safeZonePlatform': safeZonePlatform.name,
      if (lastExportedPath != null) 'lastExportedPath': lastExportedPath,
      'exportCount': exportCount,
      'createdAtMs': createdAtMs,
      'updatedAtMs': updatedAtMs,
    };
  }

  /// Migrates older schema payloads forward safely before deserializing.
  static Map<String, dynamic> migrateJson(Map<String, dynamic> raw) {
    final map = Map<String, dynamic>.from(raw);
    final version = (map['schemaVersion'] as num?)?.toInt() ?? 0;
    if (version < 1) {
      map['schemaVersion'] = 1;
      map['style'] ??= const SubtitleStyleConfig().toJson();
      map['videoFilter'] ??= const VideoFilterConfig().toJson();
      map['exportConfig'] ??= const ExportConfig().toJson();
      map['updatedAtMs'] ??= map['createdAtMs'];
    }
    return map;
  }

  factory ReelProject.fromJson(Map<String, dynamic> raw) {
    final json = migrateJson(raw);

    List<WordToken> parseTokens(dynamic list) {
      if (list is! List) return const [];
      return list
          .whereType<Map>()
          .map((m) => WordToken.fromJson(Map<String, dynamic>.from(m)))
          .toList(growable: false);
    }

    final rawBlocks = json['blocks'];
    final blocks = rawBlocks is List
        ? rawBlocks
            .whereType<Map>()
            .map((m) => CaptionBlock.fromJson(Map<String, dynamic>.from(m)))
            .toList(growable: false)
        : const <CaptionBlock>[];

    final rawOverlays = json['overlays'];
    final overlays = rawOverlays is List
        ? rawOverlays
            .whereType<Map>()
            .map((m) => OverlayLayer.fromJson(Map<String, dynamic>.from(m)))
            .toList(growable: false)
        : const <OverlayLayer>[];

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    return ReelProject(
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 1,
      id: (json['id'] ?? 'proj_$nowMs').toString(),
      name: (json['name'] ?? 'Untitled Reel').toString(),
      videoPath: (json['videoPath'] ?? '').toString(),
      thumbnailPath: json['thumbnailPath']?.toString(),
      videoWidth: (json['videoWidth'] as num?)?.toInt() ?? 1080,
      videoHeight: (json['videoHeight'] as num?)?.toInt() ?? 1920,
      videoRotation: (json['videoRotation'] as num?)?.toInt() ?? 0,
      durationSeconds: (json['durationSeconds'] as num?)?.toDouble() ?? 0.0,
      originalAsrTokens: parseTokens(json['originalAsrTokens']),
      aiCorrectedTokens: parseTokens(json['aiCorrectedTokens']),
      blocks: blocks,
      style: json['style'] is Map
          ? SubtitleStyleConfig.fromJson(
              Map<String, dynamic>.from(json['style'] as Map),
            )
          : const SubtitleStyleConfig(),
      videoFilter: json['videoFilter'] is Map
          ? VideoFilterConfig.fromJson(
              Map<String, dynamic>.from(json['videoFilter'] as Map),
            )
          : const VideoFilterConfig(),
      overlays: overlays,
      brandKitId: json['brandKitId']?.toString(),
      selectedCommercialTemplateId:
          json['selectedCommercialTemplateId']?.toString(),
      exportConfig: json['exportConfig'] is Map
          ? ExportConfig.fromJson(
              Map<String, dynamic>.from(json['exportConfig'] as Map),
            )
          : const ExportConfig(),
      safeZonePlatform:
          SafeZonePlatform.fromName(json['safeZonePlatform']?.toString()),
      lastExportedPath: json['lastExportedPath']?.toString(),
      exportCount: (json['exportCount'] as num?)?.toInt() ?? 0,
      createdAtMs: (json['createdAtMs'] as num?)?.toInt() ?? nowMs,
      updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? nowMs,
    );
  }
}
