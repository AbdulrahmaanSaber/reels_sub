import 'package:flutter/foundation.dart';
import 'package:reels_sub/models/export_config.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/models/video_filter_config.dart';

/// Reusable shop/creator branding identity applied with one tap to any video.
@immutable
class BrandKit {
  const BrandKit({
    required this.id,
    required this.name,
    this.logoPath,
    this.primaryColorArgb = 0xFFFF7A00,
    this.secondaryColorArgb = 0xFFFFFFFF,
    this.highlightColorArgb = 0xFFFFD600,
    this.font = SubtitleFont.cairo,
    this.defaultPresetId = 'orange_sticker_pop',
    this.defaultCommercialTemplateId = 'street_offers',
    this.defaultMarginV = 380,
    this.defaultFilter = const VideoFilterConfig(
      preset: VideoFilterPreset.vibrantShop,
      intensity: 0.85,
    ),
    this.phone = '',
    this.whatsapp = '',
    this.socialHandle = '',
    this.ctaText = '',
    this.vocabulary = const [],
    this.defaultResolution = ExportResolution.p1080,
    this.isDefault = false,
    this.watermarkPosX = 0.85,
    this.watermarkPosY = 0.09,
    this.watermarkScale = 0.14,
    this.watermarkOpacity = 0.90,
  });

  final String id;
  final String name;
  final String? logoPath;
  final int primaryColorArgb;
  final int secondaryColorArgb;
  final int highlightColorArgb;
  final SubtitleFont font;
  final String defaultPresetId;
  final String defaultCommercialTemplateId;
  final int defaultMarginV;
  final VideoFilterConfig defaultFilter;
  final String phone;
  final String whatsapp;
  final String socialHandle;
  final String ctaText;
  final List<String> vocabulary;
  final ExportResolution defaultResolution;
  final bool isDefault;
  final double watermarkPosX;
  final double watermarkPosY;
  final double watermarkScale;
  final double watermarkOpacity;

  String get formattedContactLine {
    final parts = <String>[
      if (name.trim().isNotEmpty) name.trim(),
      if (whatsapp.trim().isNotEmpty) 'واتساب: ${whatsapp.trim()}'
      else if (phone.trim().isNotEmpty) phone.trim(),
      if (socialHandle.trim().isNotEmpty) socialHandle.trim(),
      if (ctaText.trim().isNotEmpty) ctaText.trim(),
    ];
    return parts.join(' • ');
  }

  BrandKit copyWith({
    String? id,
    String? name,
    String? logoPath,
    bool clearLogoPath = false,
    int? primaryColorArgb,
    int? secondaryColorArgb,
    int? highlightColorArgb,
    SubtitleFont? font,
    String? defaultPresetId,
    String? defaultCommercialTemplateId,
    int? defaultMarginV,
    VideoFilterConfig? defaultFilter,
    String? phone,
    String? whatsapp,
    String? socialHandle,
    String? ctaText,
    List<String>? vocabulary,
    ExportResolution? defaultResolution,
    bool? isDefault,
    double? watermarkPosX,
    double? watermarkPosY,
    double? watermarkScale,
    double? watermarkOpacity,
  }) {
    return BrandKit(
      id: id ?? this.id,
      name: name ?? this.name,
      logoPath: clearLogoPath ? null : (logoPath ?? this.logoPath),
      primaryColorArgb: primaryColorArgb ?? this.primaryColorArgb,
      secondaryColorArgb: secondaryColorArgb ?? this.secondaryColorArgb,
      highlightColorArgb: highlightColorArgb ?? this.highlightColorArgb,
      font: font ?? this.font,
      defaultPresetId: defaultPresetId ?? this.defaultPresetId,
      defaultCommercialTemplateId:
          defaultCommercialTemplateId ?? this.defaultCommercialTemplateId,
      defaultMarginV: defaultMarginV ?? this.defaultMarginV,
      defaultFilter: defaultFilter ?? this.defaultFilter,
      phone: phone ?? this.phone,
      whatsapp: whatsapp ?? this.whatsapp,
      socialHandle: socialHandle ?? this.socialHandle,
      ctaText: ctaText ?? this.ctaText,
      vocabulary: vocabulary ?? this.vocabulary,
      defaultResolution: defaultResolution ?? this.defaultResolution,
      isDefault: isDefault ?? this.isDefault,
      watermarkPosX: watermarkPosX ?? this.watermarkPosX,
      watermarkPosY: watermarkPosY ?? this.watermarkPosY,
      watermarkScale: watermarkScale ?? this.watermarkScale,
      watermarkOpacity: watermarkOpacity ?? this.watermarkOpacity,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      if (logoPath != null) 'logoPath': logoPath,
      'primaryColorArgb': primaryColorArgb,
      'secondaryColorArgb': secondaryColorArgb,
      'highlightColorArgb': highlightColorArgb,
      'font': font.name,
      'defaultPresetId': defaultPresetId,
      'defaultCommercialTemplateId': defaultCommercialTemplateId,
      'defaultMarginV': defaultMarginV,
      'defaultFilter': defaultFilter.toJson(),
      'phone': phone,
      'whatsapp': whatsapp,
      'socialHandle': socialHandle,
      'ctaText': ctaText,
      'vocabulary': vocabulary,
      'defaultResolution': defaultResolution.name,
      'isDefault': isDefault,
      'watermarkPosX': watermarkPosX,
      'watermarkPosY': watermarkPosY,
      'watermarkScale': watermarkScale,
      'watermarkOpacity': watermarkOpacity,
    };
  }

  factory BrandKit.fromJson(Map<String, dynamic> json) {
    final rawFilter = json['defaultFilter'];
    final rawVocab = json['vocabulary'];
    return BrandKit(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'My Shop').toString(),
      logoPath: json['logoPath']?.toString(),
      primaryColorArgb:
          (json['primaryColorArgb'] as num?)?.toInt() ?? 0xFFFF7A00,
      secondaryColorArgb:
          (json['secondaryColorArgb'] as num?)?.toInt() ?? 0xFFFFFFFF,
      highlightColorArgb:
          (json['highlightColorArgb'] as num?)?.toInt() ?? 0xFFFFD600,
      font: SubtitleFont.fromName(json['font']?.toString()),
      defaultPresetId:
          (json['defaultPresetId'] ?? 'orange_sticker_pop').toString(),
      defaultCommercialTemplateId:
          (json['defaultCommercialTemplateId'] ?? 'street_offers').toString(),
      defaultMarginV: (json['defaultMarginV'] as num?)?.toInt() ?? 380,
      defaultFilter: rawFilter is Map<String, dynamic>
          ? VideoFilterConfig.fromJson(rawFilter)
          : (rawFilter is Map
              ? VideoFilterConfig.fromJson(Map<String, dynamic>.from(rawFilter))
              : const VideoFilterConfig()),
      phone: (json['phone'] ?? '').toString(),
      whatsapp: (json['whatsapp'] ?? '').toString(),
      socialHandle: (json['socialHandle'] ?? '').toString(),
      ctaText: (json['ctaText'] ?? '').toString(),
      vocabulary: rawVocab is List
          ? rawVocab.map((e) => e.toString()).toList(growable: false)
          : const [],
      defaultResolution:
          ExportResolution.fromName(json['defaultResolution']?.toString()),
      isDefault: json['isDefault'] as bool? ?? false,
      watermarkPosX: (json['watermarkPosX'] as num?)?.toDouble() ?? 0.85,
      watermarkPosY: (json['watermarkPosY'] as num?)?.toDouble() ?? 0.09,
      watermarkScale: (json['watermarkScale'] as num?)?.toDouble() ?? 0.14,
      watermarkOpacity: (json['watermarkOpacity'] as num?)?.toDouble() ?? 0.90,
    );
  }
}
