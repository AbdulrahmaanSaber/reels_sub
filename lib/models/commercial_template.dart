import 'package:flutter/foundation.dart';
import 'package:reels_sub/models/safe_zone_config.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/models/video_filter_config.dart';

/// High-level one-tap commercial template combining caption preset, video
/// color filter, grouping density, safe-zone placement, and optional motion.
@immutable
class CommercialTemplate {
  const CommercialTemplate({
    required this.id,
    required this.nameEn,
    required this.nameAr,
    required this.descriptionEn,
    required this.descriptionAr,
    required this.captionPreset,
    required this.videoFilter,
    this.recommendedSafeZone = SafeZonePlatform.instagramReels,
    this.enableOpeningHookSuggestion = false,
    this.isCustom = false,
  });

  final String id;
  final String nameEn;
  final String nameAr;
  final String descriptionEn;
  final String descriptionAr;
  final SubtitleStylePreset captionPreset;
  final VideoFilterConfig videoFilter;
  final SafeZonePlatform recommendedSafeZone;
  final bool enableOpeningHookSuggestion;
  final bool isCustom;

  SubtitleStyleConfig applyToStyle(SubtitleStyleConfig current) {
    return current.applyPreset(captionPreset, updateMaxWords: true);
  }

  static const List<CommercialTemplate> builtInTemplates = [
    CommercialTemplate(
      id: 'street_offers',
      nameEn: 'Street Offers',
      nameAr: 'عروض الشارع والمحلات',
      descriptionEn: 'Orange Sticker Pop + Vibrant Shop + strong price punch',
      descriptionAr: 'خط عريض متحرك مع ألوان محل زاهية وإبراز قوي للأسعار',
      captionPreset: SubtitleStylePreset.orangeStickerPop,
      videoFilter: VideoFilterConfig(
        preset: VideoFilterPreset.vibrantShop,
        intensity: 0.85,
      ),
    ),
    CommercialTemplate(
      id: 'fresh_products',
      nameEn: 'Fresh Products',
      nameAr: 'المنتجات الطازجة والأكل',
      descriptionEn: 'Commercial Price Impact + Warm Fresh for food & poultry',
      descriptionAr: 'إبراز الأسعار والأوزان مع فلتر دافئ يظهر طزاجة المنتج',
      captionPreset: SubtitleStylePreset.commercialPriceImpact,
      videoFilter: VideoFilterConfig(
        preset: VideoFilterPreset.warmFresh,
        intensity: 0.85,
      ),
    ),
    CommercialTemplate(
      id: 'daily_promotions',
      nameEn: 'Daily Promotions',
      nameAr: 'العروض اليومية (كاريوكي)',
      descriptionEn: 'Golden Karaoke Focus + Natural Clean clarity',
      descriptionAr: 'تلوين الكلمة المنطوقة بالذهبي مع ألوان طبيعية صافية',
      captionPreset: SubtitleStylePreset.goldenKaraokeFocus,
      videoFilter: VideoFilterConfig(
        preset: VideoFilterPreset.naturalClean,
        intensity: 0.80,
      ),
    ),
    CommercialTemplate(
      id: 'viral_shop_reel',
      nameEn: 'Viral Shop Reel',
      nameAr: 'ريل إعلاني فيرال',
      descriptionEn: 'Orange Sticker Pop + Vibrant Shop + subtle zoom & hook prompt',
      descriptionAr: 'ستيكر برتقالي + ألوان زاهية + زوم خفيف وجملة جذابة',
      captionPreset: SubtitleStylePreset.orangeStickerPop,
      videoFilter: VideoFilterConfig(
        preset: VideoFilterPreset.vibrantShop,
        intensity: 0.90,
        motionEffect: VideoMotionEffect.subtlePunchZoom,
      ),
      enableOpeningHookSuggestion: true,
    ),
    CommercialTemplate(
      id: 'premium_business',
      nameEn: 'Premium Business',
      nameAr: 'بيزنس فخم وبسيط',
      descriptionEn: 'Minimal Commercial + Cinematic Warm calm elegance',
      descriptionAr: 'تصميم هادئ وأنيق مع ألوان سينمائية دافئة',
      captionPreset: SubtitleStylePreset.minimalCommercial,
      videoFilter: VideoFilterConfig(
        preset: VideoFilterPreset.cinematicWarm,
        intensity: 0.80,
      ),
    ),
    CommercialTemplate(
      id: 'outdoor_market',
      nameEn: 'Outdoor Market',
      nameAr: 'التصوير الخارجي والشمس',
      descriptionEn: 'Bold White Sticker + Outdoor Clarity readability',
      descriptionAr: 'نص أبيض بحدود سميكة واضحة مع فلتر وضوح التصوير الخارجي',
      captionPreset: SubtitleStylePreset.boldWhiteSticker,
      videoFilter: VideoFilterConfig(
        preset: VideoFilterPreset.outdoorClarity,
        intensity: 0.85,
      ),
    ),
  ];

  static CommercialTemplate? fromId(String? id) {
    for (final t in builtInTemplates) {
      if (t.id == id) return t;
    }
    return null;
  }
}
