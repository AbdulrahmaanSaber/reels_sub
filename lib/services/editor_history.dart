import 'package:flutter/foundation.dart';
import 'package:reels_sub/models/caption_block.dart';
import 'package:reels_sub/models/overlay_layer.dart';
import 'package:reels_sub/models/safe_zone_config.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/models/video_filter_config.dart';

/// Immutable snapshot of all user-editable creative project properties so
/// Undo/Redo behaves coherently across text, styling, position, timing,
/// overlays, and filters.
@immutable
class EditorSnapshot {
  const EditorSnapshot({
    required this.blocks,
    required this.style,
    required this.videoFilter,
    required this.overlays,
    required this.safeZonePlatform,
    this.selectedCommercialTemplateId,
  });

  final List<CaptionBlock> blocks;
  final SubtitleStyleConfig style;
  final VideoFilterConfig videoFilter;
  final List<OverlayLayer> overlays;
  final SafeZonePlatform safeZonePlatform;
  final String? selectedCommercialTemplateId;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is EditorSnapshot &&
        listEquals(other.blocks, blocks) &&
        other.style == style &&
        other.videoFilter == videoFilter &&
        listEquals(other.overlays, overlays) &&
        other.safeZonePlatform == safeZonePlatform &&
        other.selectedCommercialTemplateId == selectedCommercialTemplateId;
  }

  @override
  int get hashCode => Object.hash(
        Object.hashAll(blocks),
        style,
        videoFilter,
        Object.hashAll(overlays),
        safeZonePlatform,
        selectedCommercialTemplateId,
      );
}

/// Bounded undo/redo stack for the editor.
class EditorHistory {
  EditorHistory({this.maxDepth = 40});

  final int maxDepth;
  final List<EditorSnapshot> _undoStack = [];
  final List<EditorSnapshot> _redoStack = [];

  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;

  void clear() {
    _undoStack.clear();
    _redoStack.clear();
  }

  void pushUndo(EditorSnapshot snapshot) {
    if (_undoStack.isNotEmpty && _undoStack.last == snapshot) {
      return;
    }
    _undoStack.add(snapshot);
    if (_undoStack.length > maxDepth) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
  }

  EditorSnapshot? undo(EditorSnapshot current) {
    if (_undoStack.isEmpty) return null;
    final previous = _undoStack.removeLast();
    _redoStack.add(current);
    return previous;
  }

  EditorSnapshot? redo(EditorSnapshot current) {
    if (_redoStack.isEmpty) return null;
    final next = _redoStack.removeLast();
    _undoStack.add(current);
    return next;
  }
}
