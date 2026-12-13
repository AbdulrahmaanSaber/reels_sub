import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reels_sub/l10n/app_localizations.dart';
import 'package:reels_sub/models/caption_block.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/models/word_token.dart';
import 'package:reels_sub/providers/editor_provider.dart';
import 'package:reels_sub/providers/projects_provider.dart';
import 'package:reels_sub/services/caption_editor_logic.dart';
import 'package:reels_sub/services/caption_text_sanitizer.dart';
import 'package:reels_sub/services/stt_service.dart';
import 'package:reels_sub/theme/app_theme.dart';
import 'package:reels_sub/widgets/text_editor_tab.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrapEditorTab({
  required ProviderContainer container,
  required ValueChanged<double> onSeek,
}) {
  return UncontrolledProviderScope(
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
        body: TextEditorTab(onSeekToSeconds: onSeek),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('CaptionTextSanitizer & Bidi Isolation', () {
    test('strips invisible bidi controls while preserving Arabic diacritics, digits, Latin, and emoji', () {
      const whatsappPasted =
          '\u200F\u202Bعُرُوضْ النهارده\u202C على \u2066كيلو البانيه\u2069 بـ \u200E150 جنيه 🔥\uFEFF';
      final cleaned = CaptionTextSanitizer.stripBidiControls(whatsappPasted);
      expect(cleaned, 'عُرُوضْ النهارده على كيلو البانيه بـ 150 جنيه 🔥');
      expect(cleaned.contains('\u200F'), isFalse);
      expect(cleaned.contains('\u200E'), isFalse);
      expect(cleaned.contains('\u202B'), isFalse);
      expect(cleaned.contains('\u2066'), isFalse);
      expect(cleaned.contains('\u2069'), isFalse);
      expect(cleaned.contains('\uFEFF'), isFalse);
    });

    test('ArabicBidiSanitizingFormatter recomputes cursor offset accurately and respects IME composing', () {
      const formatter = ArabicBidiSanitizingFormatter();

      // Pasted text with LRM/RLM before and inside Arabic text
      const oldVal = TextEditingValue(
        text: 'كيلو البانيه',
        selection: TextSelection.collapsed(offset: 12),
      );
      const pastedVal = TextEditingValue(
        text: '\u200Fكيلو \u200Eالبانيه بـ 150',
        selection: TextSelection.collapsed(offset: 15),
      );
      final formatted = formatter.formatEditUpdate(oldVal, pastedVal);
      expect(formatted.text, 'كيلو البانيه بـ 150');
      // Two invisible control chars were before index 15 -> shifted cleanly by -2
      expect(formatted.selection.baseOffset, 13);

      // Active IME composing range must NOT be touched or collapsed
      const composingVal = TextEditingValue(
        text: '\u200Fالنهارده',
        selection: TextSelection.collapsed(offset: 9),
        composing: TextRange(start: 1, end: 9),
      );
      final untouched = formatter.formatEditUpdate(oldVal, composingVal);
      expect(untouched, composingVal);
    });

    test('SttService.parseSrt strips invisible bidi marks from imported captions', () {
      const srt = '''
1
00:00:00,000 --> 00:00:02,000
\u200Fعرض 3 كيلو بسعر \u202A250 جنيه\u202C
''';
      final tokens = SttService.parseSrt(srt);
      expect(tokens.map((t) => t.text).join(' '), 'عرض 3 كيلو بسعر 250 جنيه');
    });
  });

  group('TextEditorTab Arabic Caret, Insertion, Deletion & Styling', () {
    testWidgets(
        'uses system sans-serif font metrics even when display caption style uses Lalezar, and supports exact start/middle/end editing',
        (tester) async {
      final container = ProviderContainer(
        overrides: [enableBackgroundInitProvider.overrideWithValue(false)],
      );
      addTearDown(container.dispose);

      // Simulate loading a caption list starting with display font Lalezar + mixed RTL strings
      final notifier = container.read(editorProvider.notifier);
      notifier.applyCaptionPreset(SubtitleStylePreset.orangeStickerPop);
      notifier.updateStyle(
        container.read(editorProvider).style.copyWith(
              maxWordsPerBlock: 6,
              groupingMode: GroupingMode.fixedWords,
            ),
        recordHistory: false,
      );
      notifier.importSrtContent('''
1
00:00:00,000 --> 00:00:02,200
عروض النهارده على كيلو البانيه

2
00:00:03,000 --> 00:00:05,500
POV: أقوى عروض النهارده 🔥
''');

      await tester.pumpWidget(
        _wrapEditorTab(container: container, onSeek: (_) {}),
      );
      await tester.pumpAndSettle();

      final fields = tester.widgetList<TextField>(find.byType(TextField)).toList();
      expect(fields.length, 2);

      // Verify clean separation: TextField does NOT inherit Lalezar or Cairo Bold display font
      for (final f in fields) {
        expect(f.textDirection, TextDirection.rtl);
        expect(f.textAlign, TextAlign.start);
        expect(f.style?.fontFamily, 'Roboto');
        expect(f.style?.fontWeight, FontWeight.w400);
        expect(f.inputFormatters, isNotEmpty);
      }

      // Test logical character insertion & deletion at beginning, middle, and end
      final firstField = fields.first;
      final ctrl = firstField.controller!;
      expect(ctrl.text, 'عروض النهارده على كيلو البانيه');

      // Insert at middle (between 'النهارده' and ' على') -> logical offset 13
      const midIdx = 13;
      ctrl.value = const TextEditingValue(
        text: 'عروض النهارده الطازة على كيلو البانيه',
        selection: TextSelection.collapsed(offset: midIdx + 7),
      );
      firstField.onChanged?.call(ctrl.text);
      await tester.pump();
      expect(
        container.read(editorProvider).blocks.first.editableText,
        'عروض النهارده الطازة على كيلو البانيه',
      );
      // Cursor stays exactly where the user typed (NOT jumped to end)
      expect(ctrl.selection.baseOffset, midIdx + 7);

      // Delete a single character at the beginning ('ع' -> 'روض ...')
      ctrl.value = const TextEditingValue(
        text: 'روض النهارده الطازة على كيلو البانيه',
        selection: TextSelection.collapsed(offset: 0),
      );
      firstField.onChanged?.call(ctrl.text);
      await tester.pump();
      expect(
        container.read(editorProvider).blocks.first.editableText,
        startsWith('روض '),
      );
      expect(ctrl.selection.baseOffset, 0);

      // Multiline + Arabic diacritics + percentage + English + repeated letters
      const complexCases = [
        'كيلو البانيه بـ 150 جنيه',
        'عرض 3 كيلو بسعر 250 جنيه',
        'خصم 25% على جميع المنتجات\nفراخ طازجججة',
        'عُرُوضٌ حَصْرِيَّةٌ اليوم',
      ];
      for (final sample in complexCases) {
        final updated = CaptionEditorLogic.updateBlockFromEditableText(
          const CaptionBlock(
            id: 'tmp',
            words: [WordToken(index: 0, text: 'أصل', start: 0.0, end: 2.0)],
          ),
          '\u200F$sample\u200E',
        );
        expect(updated.editableText, sample);
      }
    });
  });
}
