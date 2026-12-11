import 'package:flutter/foundation.dart';

/// A single user-managed vocabulary or correction entry in the personal dictionary.
@immutable
class DictionaryEntry {
  const DictionaryEntry({
    required this.id,
    required this.wrongText,
    required this.correctText,
    this.isEnabled = true,
    this.brandKitId,
  });

  final String id;

  /// Misrecognized ASR text (may be empty if [correctText] is a pure domain hint).
  final String wrongText;

  /// Desired spelling / Egyptian phrasing / brand term.
  final String correctText;

  final bool isEnabled;
  final String? brandKitId;

  bool get isCorrectionPair =>
      wrongText.trim().isNotEmpty && correctText.trim().isNotEmpty;

  DictionaryEntry copyWith({
    String? id,
    String? wrongText,
    String? correctText,
    bool? isEnabled,
    String? brandKitId,
    bool clearBrandKitId = false,
  }) {
    return DictionaryEntry(
      id: id ?? this.id,
      wrongText: wrongText ?? this.wrongText,
      correctText: correctText ?? this.correctText,
      isEnabled: isEnabled ?? this.isEnabled,
      brandKitId: clearBrandKitId ? null : (brandKitId ?? this.brandKitId),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'wrongText': wrongText,
      'correctText': correctText,
      'isEnabled': isEnabled,
      if (brandKitId != null) 'brandKitId': brandKitId,
    };
  }

  factory DictionaryEntry.fromJson(Map<String, dynamic> json) {
    return DictionaryEntry(
      id: (json['id'] ?? '').toString(),
      wrongText: (json['wrongText'] ?? '').toString(),
      correctText: (json['correctText'] ?? '').toString(),
      isEnabled: json['isEnabled'] as bool? ?? true,
      brandKitId: json['brandKitId']?.toString(),
    );
  }
}
