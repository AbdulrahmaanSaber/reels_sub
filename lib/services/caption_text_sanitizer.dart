import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Enforces clean separation between raw logical editing strings and
/// rendering-only Unicode directional markers / ASS markup.
/// Strips invisible directional control characters (`U+200E`, `U+200F`,
/// `U+061C`, `U+202A`–`U+202E`, `U+2066`–`U+2069`, `U+FEFF`) while strictly
/// preserving legitimate Arabic letters, diacritics (tashkeel), tatweel,
/// Western & Arabic-Indic digits, punctuation, Latin, spaces, and emoji.
class CaptionTextSanitizer {
  const CaptionTextSanitizer._();

  static final RegExp bidiControlRegex = RegExp(
    r'[\u200E\u200F\u061C\u202A-\u202E\u2066-\u2069\uFEFF]',
  );

  /// Removes invisible Unicode bidi control characters without touching
  /// Arabic letters, combining marks/diacritics, digits, punctuation, or whitespace.
  static String stripBidiControls(String text) {
    if (text.isEmpty || !bidiControlRegex.hasMatch(text)) return text;
    return text.replaceAll(bidiControlRegex, '');
  }

  /// Sanitizes user-edited or pasted caption text (e.g. from WhatsApp)
  /// into canonical `\n`-normalized logical text ready for word tokenization.
  static String sanitizeForEditing(String text) {
    final normalizedLines =
        text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    return stripBidiControls(normalizedLines);
  }
}

/// System sans-serif + native Arabic fallback TextStyle for TextFields so Android
/// SkParagraph caret positions match glyph positions accurately regardless of
/// the active decorative display font chosen for video export (e.g. Cairo/Lalezar).
const TextStyle arabicEditorFieldTextStyle = TextStyle(
  fontFamily: 'Roboto',
  fontFamilyFallback: <String>[
    'Noto Naskh Arabic',
    'Noto Sans Arabic',
    'sans-serif',
  ],
  fontSize: 16,
  fontWeight: FontWeight.w400,
  height: 1.45,
  letterSpacing: 0.0,
);

/// Strips pasted invisible Unicode bidi controls cleanly without disturbing
/// active Android IME composing ranges or cursor offsets.
class ArabicBidiSanitizingFormatter extends TextInputFormatter {
  const ArabicBidiSanitizingFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // Never mutate text while the native Android keyboard has an active
    // composing span (autocorrect / predictive input).
    if (newValue.composing.isValid && !newValue.composing.isCollapsed) {
      return newValue;
    }
    if (!CaptionTextSanitizer.bidiControlRegex.hasMatch(newValue.text)) {
      return newValue;
    }

    final clean = CaptionTextSanitizer.stripBidiControls(newValue.text);

    int mapOffset(int rawOffset) {
      final safe = rawOffset.clamp(0, newValue.text.length);
      final prefix = newValue.text.substring(0, safe);
      return CaptionTextSanitizer.stripBidiControls(prefix).length;
    }

    final sel = newValue.selection;
    final mappedSelection = sel.isValid
        ? TextSelection(
            baseOffset: mapOffset(sel.baseOffset),
            extentOffset: mapOffset(sel.extentOffset),
            affinity: sel.affinity,
            isDirectional: sel.isDirectional,
          )
        : TextSelection.collapsed(offset: clean.length);

    return TextEditingValue(
      text: clean,
      selection: mappedSelection,
      composing: TextRange.empty,
    );
  }
}
