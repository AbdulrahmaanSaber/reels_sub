import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/material.dart';

/// Complete bilingual (Egyptian-friendly Arabic + English) localization catalog.
/// Interface language stays strictly independent of speech transcription language.
class AppLocalizations {
  AppLocalizations(this.locale);

  final Locale locale;

  bool get isArabic => locale.languageCode == 'ar';

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static const List<Locale> supportedLocales = [
    Locale('ar'),
    Locale('en'),
  ];

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        AppLocalizations(const Locale('en'));
  }

  String _t(String en, String ar) => isArabic ? ar : en;

  // App & Home
  String get appTitle => 'ReelsSub';
  String get newVideo => _t('New Video', 'فيديو جديد');
  String get myProjects => _t('My Projects', 'مشاريعي');
  String get drafts => _t('Draft', 'مسودة');
  String get exported => _t('Exported', 'تم التصدير');
  String get noProjectsYet => _t(
        'No projects yet. Pick a reel to start creating Arabic captions.',
        'مفيش مشاريع لسه. اختار فيديو وابدأ عمل ترجمة احترافية للريلز.',
      );
  String get favoriteTemplates => _t('Favorite Templates', 'القوالب المفضلة');
  String get recentTemplates => _t('Recently Used', 'المستخدم مؤخراً');
  String get resumeProject => _t('Resume', 'استكمال');
  String get rename => _t('Rename', 'إعادة تسمية');
  String get duplicate => _t('Duplicate', 'نسخ المشروع');
  String get delete => _t('Delete', 'حذف');
  String get reExport => _t('Re-export', 'إعادة تصدير');
  String get missingVideoTitle =>
      _t('Source Video Missing', 'ملف الفيديو الأصلي غير موجود');
  String get missingVideoBody => _t(
        'The source video moved or was deleted from device storage. You can relink another video or delete this draft.',
        'الفيديو الأصلي اتنقل أو اتمسح من الموبايل. تقدر تختار الفيديو تاني أو تحذف المسودة.',
      );
  String get relinkVideo => _t('Relink Video', 'ربط فيديو');

  // Modes & Navigation
  String get quickMode => _t('Quick', 'الوضع السريع');
  String get proMode => _t('Pro', 'الوضع الاحترافي');
  String get undo => _t('Undo', 'تراجع');
  String get redo => _t('Redo', 'إعادة');
  String get generateCaptions => _t('Generate Captions', 'إنشاء الترجمة');
  String get regenerateCaptions => _t('Regenerate', 'إعادة تفريغ');
  String get exportVideo => _t('Export', 'تصدير الفيديو');
  String get saveDraft => _t('Save Draft', 'حفظ المسودة');
  String get savedAutoDraft => _t('Draft saved', 'تم حفظ المسودة');

  // Editor Tabs
  String get tabTemplates => _t('Templates', 'اختر القالب');
  String get tabFilters => _t('Filters', 'الفلاتر');
  String get tabHookBrand => _t('Hook & Brand', 'الجملة والهوية');
  String get tabTextReview => _t('Text & Review', 'مراجعة الترجمة');
  String get tabStyle => _t('Style', 'التنسيق والألوان');
  String get tabText => _t('Text', 'تعديل الكلام');
  String get tabTimeline => _t('Timeline', 'الخط الزمني');
  String get tabOverlays => _t('Overlays', 'النصوص واللوجو');

  // Processing Modes & Stages
  String get processingMode => _t('Transcription Speed', 'وضع المعالجة');
  String get modeFast => _t('Fast (Online)', 'سريع (أونلاين)');
  String get modeFastDesc => _t(
        'Groq Whisper + Gemini text proofreading (~4-7s)',
        'تفريغ Groq + تصحيح Gemini السريع بالنص (~4-7 ثواني)',
      );
  String get modeHighestAccuracy =>
      _t('Highest Accuracy (Online Audio)', 'أعلى دقة (أونلاين بالصوت)');
  String get modeHighestAccuracyDesc => _t(
        'Sends audio directly to Gemini so prices & Egyptian words are verified by ear',
        'يرسل الصوت مباشرة لـ Gemini لسماع الأسعار والكلمات المصرية بدقة عالية',
      );
  String get modeOffline => _t('100% Offline (On-Device)', 'أوفلاين بالكامل (على الجهاز)');
  String get modeOfflineDesc => _t(
        'Zero internet needed. Runs locally on your phone with Whisper',
        'بدون إنترنت نهائياً — يشتغل محلياً على موبايلك',
      );

  // Templates & Styling
  String get commercialTemplates =>
      _t('One-Tap Commercial Templates', 'قوالب تجارية بضغطة واحدة');
  String get captionPresets => _t('Caption Styles', 'ستايلات الترجمة');
  String get displayMode => _t('Display Style', 'طريقة العرض');
  String get animation => _t('Animation', 'حركة الظهور');
  String get grouping => _t('Caption Grouping', 'تجميع الكلمات');
  String get maxWordsPerCaption => _t('Words per caption', 'أقصى كلمات بالسطر');
  String get regroup => _t('Re-group', 'إعادة تجميع');
  String get saveCustomTemplate =>
      _t('Save as My Template', 'حفظ كقالب خاص');
  String get arabicFont => _t('Arabic Font', 'الخط العربي');
  String get fontSize => _t('Caption Size', 'حجم الخط');
  String get captionPosition => _t('Caption Height', 'ارتفاع الترجمة');
  String get textColor => _t('Text Color', 'لون النص');
  String get outlineColor => _t('Outline Color', 'لون الحدود');
  String get outlineThickness => _t('Outline Thickness', 'سمك الحدود');
  String get boxColor => _t('Box Background', 'لون الخلفية');
  String get highlightColor => _t('Highlight Color', 'لون التمييز');
  String get highlightStrength => _t('Price & Offer Emphasis', 'قوة إبراز الأسعار');
  String get numeralStyle => _t('Numbers Style', 'شكل الأرقام');
  String get tiltRotation => _t('Sticker Tilt (-/+°)', 'ميلان الستيكر');

  // Filters
  String get videoFilters => _t('Video Color Filters', 'فلاتر ألوان الفيديو');
  String get filterIntensity => _t('Filter Intensity', 'قوة الفلتر');
  String get beforeAfterHold => _t('Before / After', 'قبل / بعد');
  String get advancedColorControls =>
      _t('Advanced Color Tuning', 'ضبط الألوان المتقدم');
  String get motionEffects => _t('Optional Video Zoom', 'حركة زوم خفيفة');

  // Overlays & Brand Kits
  String get openingHook => _t('Opening Hook (POV)', 'جملة البداية الجاذبة (POV)');
  String get hookHint => _t(
        'e.g. POV: لما تلاقي عروض فراخ بالسعر ده',
        'مثال: POV: لما تلاقي عروض فراخ بالسعر ده',
      );
  String get promoBadges => _t('Promotional Badges', 'شارات العروض');
  String get contactInfo => _t('Shop Contact Bar', 'بيانات التواصل');
  String get logoWatermark => _t('Shop Logo / Watermark', 'لوجو المحل');
  String get pickLogo => _t('Choose Logo PNG', 'اختيار صورة اللوجو');
  String get brandKits => _t('Brand Kits', 'هويات المحل (Brand Kits)');
  String get applyBrandKit => _t('Apply Brand Kit', 'تطبيق هوية المحل');
  String get manageBrandKits => _t('Manage Brand Kits', 'إدارة الهويات');

  // Caption Timing Slider
  String get captionTiming => _t('Caption Timing', 'توقيت السطر');
  String get captionStart => _t('Start', 'البداية');
  String get captionEnd => _t('End', 'النهاية');
  String get captionDuration => _t('Duration', 'المدة');
  String get resetTiming => _t('Reset timing', 'إعادة التوقيت');
  String get playCaption => _t('Play caption', 'تشغيل السطر');
  String get fullVideoRange => _t('Full', 'كامل');
  String get secondsShort => _t('s', 'ث');

  // Smart Review & Personal Dictionary
  String get smartReview => _t('Smart Review', 'مراجعة الترجمة');
  String get reviewCapturesCount =>
      _t('items to check', 'تعديلات مقترحة للمراجعة');
  String get allLooksGood => _t(
        'All prices and words look consistent!',
        'كل الأسعار والكلمات تبدو سليمة ومتناسقة!',
      );
  String get accept => _t('Accept', 'اعتماد');
  String get reject => _t('Keep Original', 'إبقاء الأصلي');
  String get playSnippet => _t('Play Audio', 'سماع المقطع');
  String get saveToDictionary => _t('Add to Dictionary', 'حفظ بالقاموس');
  String get personalDictionary => _t('Personal Dictionary', 'القاموس الشخصي');
  String get addWordRule => _t('Add Word / Correction', 'إضافة كلمة أو تصحيح');

  // Timeline & Silences
  String get syncOffset => _t('Sync Offset', 'ضبط التزامن');
  String get silenceSuggestions =>
      _t('Silence Pause Suggestions', 'اقتراحات السكتات الصامتة');
  String get detectSilences => _t('Scan Pauses', 'فحص السكتات');

  // Export
  String get chooseExportResolution =>
      _t('Export Resolution', 'دقة التصدير');
  String get exportFormat => _t('Format', 'نوع الملف');
  String get previewExport5s => _t('Preview 5s Render', 'معاينة تصدير 5 ثواني');
  String get unresolvedPriceWarning => _t(
        'There are unreviewed price or number changes in Smart Review. You can still export or review them first.',
        'في تعديلات أسعار أو أرقام لسه ما اتراجعتش في المراجعة الذكية. تحب تصدّر عادي ولا تراجعها الأول؟',
      );
  String get exportAnyway => _t('Export Now', 'تصدير الآن');
  String get reviewFirst => _t('Review First', 'مراجعة أولاً');
  String get share => _t('Share', 'مشاركة');
  String get done => _t('Done', 'تم');
  String get cancel => _t('Cancel', 'إلغاء');
  String get save => _t('Save', 'حفظ');

  // Settings
  String get settings => _t('Settings', 'الإعدادات');
  String get language => _t('App Language', 'لغة التطبيق');
  String get theme => _t('Appearance', 'المظهر');
  String get themeDark => _t('Dark', 'داكن');
  String get themeLight => _t('Light', 'فاتح');
  String get themeSystem => _t('System', 'تلقائي');
  String get advancedSettings => _t('Advanced Settings', 'إعدادات متقدمة');
  String get pipelineLogs => _t('Pipeline Logs & Diff', 'سجلات التشغيل والمقارنة');
  String get importSrt => _t('Import .SRT', 'استيراد ملف .SRT');
  String get loadDemo => _t('Load Egyptian Demo', 'تجربة نص مصري جاهز');

  // Gemini Multi-Model Fallback
  String get geminiAutoFallback => _t(
        'Automatic Gemini Model Fallback',
        'التبديل التلقائي لموديلات Gemini',
      );
  String get geminiAutoFallbackDesc => _t(
        'Try alternative compatible Gemini models automatically if the selected model fails.',
        'تجربة موديلات Gemini بديلة تلقائياً إذا تعذر استجابة الموديل المفضل.',
      );
  String get geminiFallbackOrder =>
      _t('Fallback Models Order', 'ترتيب الموديلات البديلة');
  String get resetDefaults => _t('Reset', 'افتراضي');
  String get stop => _t('Stop', 'إيقاف');
  String get geminiProgressPrimary => _t(
        'Proofreading captions with Gemini...',
        'جاري تصحيح الترجمة باستخدام Gemini...',
      );
  String get geminiProgressSwitching => _t(
        'Primary model did not respond, trying another model...',
        'الموديل الأساسي لم يستجب، جاري تجربة موديل آخر...',
      );
  String get geminiProgressAlternative => _t(
        'Trying an alternative Gemini model...',
        'جاري المحاولة باستخدام موديل Gemini بديل...',
      );
  String get geminiProgressSuccess => _t(
        'Caption proofreading succeeded.',
        'تم الحصول على نتيجة تصحيح ناجحة.',
      );
  String get geminiProgressExhausted => _t(
        'Could not complete proofreading after trying available models.',
        'تعذر إكمال التصحيح بعد تجربة الموديلات المتاحة.',
      );
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) =>
      locale.languageCode == 'ar' || locale.languageCode == 'en';

  @override
  Future<AppLocalizations> load(Locale locale) =>
      SynchronousFuture<AppLocalizations>(AppLocalizations(locale));

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

extension AppLocalizationsContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}
