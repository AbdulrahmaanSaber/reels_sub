import 'package:flutter/foundation.dart';

enum ExportResolution {
  p720(labelEn: '720p (Smaller file)', labelAr: '720p (حجم أصغر)', shortAxis: 720),
  p1080(labelEn: '1080p (High quality)', labelAr: '1080p (جودة عالية)', shortAxis: 1080),
  original(labelEn: 'Original resolution', labelAr: 'الدقة الأصلية', shortAxis: null);

  const ExportResolution({
    required this.labelEn,
    required this.labelAr,
    required this.shortAxis,
  });

  final String labelEn;
  final String labelAr;
  final int? shortAxis;

  static ExportResolution fromName(String? name) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return ExportResolution.p1080;
  }
}

enum ExportQuality {
  compact(labelEn: 'Compact (Fast)', labelAr: 'مضغوط (سريع)', crf: 22, preset: 'veryfast'),
  balanced(labelEn: 'Balanced', labelAr: 'متوازن', crf: 18, preset: 'fast'),
  high(labelEn: 'Studio Quality', labelAr: 'أعلى جودة', crf: 16, preset: 'medium');

  const ExportQuality({
    required this.labelEn,
    required this.labelAr,
    required this.crf,
    required this.preset,
  });

  final String labelEn;
  final String labelAr;
  final int crf;
  final String preset;

  static ExportQuality fromName(String? name) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return ExportQuality.balanced;
  }
}

enum ExportFormat {
  burnedMp4(labelEn: 'Video (MP4)', labelAr: 'فيديو بالترجمة MP4'),
  srtOnly(labelEn: 'Subtitles (.SRT)', labelAr: 'ملف ترجمة .SRT'),
  assOnly(labelEn: 'Styled Subtitles (.ASS)', labelAr: 'ملف تنسيق .ASS');

  const ExportFormat({required this.labelEn, required this.labelAr});
  final String labelEn;
  final String labelAr;

  static ExportFormat fromName(String? name) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return ExportFormat.burnedMp4;
  }
}

@immutable
class ExportConfig {
  const ExportConfig({
    this.resolution = ExportResolution.p1080,
    this.quality = ExportQuality.balanced,
    this.format = ExportFormat.burnedMp4,
    this.reencodeAudioWhenMotionUsed = true,
  });

  final ExportResolution resolution;
  final ExportQuality quality;
  final ExportFormat format;
  final bool reencodeAudioWhenMotionUsed;

  ExportConfig copyWith({
    ExportResolution? resolution,
    ExportQuality? quality,
    ExportFormat? format,
    bool? reencodeAudioWhenMotionUsed,
  }) {
    return ExportConfig(
      resolution: resolution ?? this.resolution,
      quality: quality ?? this.quality,
      format: format ?? this.format,
      reencodeAudioWhenMotionUsed:
          reencodeAudioWhenMotionUsed ?? this.reencodeAudioWhenMotionUsed,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'resolution': resolution.name,
      'quality': quality.name,
      'format': format.name,
      'reencodeAudioWhenMotionUsed': reencodeAudioWhenMotionUsed,
    };
  }

  factory ExportConfig.fromJson(Map<String, dynamic> json) {
    return ExportConfig(
      resolution: ExportResolution.fromName(json['resolution']?.toString()),
      quality: ExportQuality.fromName(json['quality']?.toString()),
      format: ExportFormat.fromName(json['format']?.toString()),
      reencodeAudioWhenMotionUsed:
          json['reencodeAudioWhenMotionUsed'] as bool? ?? true,
    );
  }
}
