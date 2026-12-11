import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:reels_sub/models/reel_project.dart';

/// Durable, atomic project persistence under app documents (`reelssub_projects/`).
/// Avoids storing video blobs in JSON; cleans temporary files safely.
class ProjectStorageService {
  ProjectStorageService({Future<Directory> Function()? rootDirProvider})
      : _rootDirProvider = rootDirProvider;

  static const String _projectsFolder = 'reelssub_projects';
  static const String _thumbsFolder = 'reelssub_thumbs';

  final Future<Directory> Function()? _rootDirProvider;

  Future<Directory> _baseDir() async {
    return _rootDirProvider != null
        ? _rootDirProvider()
        : getApplicationDocumentsDirectory();
  }

  Future<Directory> _projectsDir() async {
    final base = await _baseDir();
    final dir = Directory('${base.path}/$_projectsFolder');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<Directory> thumbsDir() async {
    final base = await _baseDir();
    final dir = Directory('${base.path}/$_thumbsFolder');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<String> projectFilePath(String projectId) async {
    final dir = await _projectsDir();
    return '${dir.path}/$projectId.json';
  }

  static int _tmpCounter = 0;

  /// Writes [project] atomically using a unique `.tmp` sibling + rename so
  /// concurrent saves for the same project never race on the same temp file.
  Future<void> saveProject(ReelProject project) async {
    final targetPath = await projectFilePath(project.id);
    final unique = '${DateTime.now().microsecondsSinceEpoch}_${_tmpCounter++}';
    final tmpFile = File('$targetPath.$unique.tmp');
    final encoded = jsonEncode(project.toJson());
    try {
      await tmpFile.writeAsString(encoded, encoding: utf8, flush: true);
      await tmpFile.rename(targetPath);
    } catch (_) {
      if (await tmpFile.exists()) {
        try {
          await tmpFile.delete();
        } catch (_) {}
      }
      rethrow;
    }
  }

  Future<ReelProject?> loadProject(String projectId) async {
    final path = await projectFilePath(projectId);
    final file = File(path);
    if (!await file.exists()) return null;
    try {
      final content = await file.readAsString(encoding: utf8);
      final decoded = jsonDecode(content);
      if (decoded is Map) {
        return ReelProject.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      // Corrupt project file returns null without crashing app startup.
    }
    return null;
  }

  /// Lists all saved projects sorted newest-modified first.
  Future<List<ReelProject>> listProjects() async {
    final dir = await _projectsDir();
    final projects = <ReelProject>[];
    await for (final entity in dir.list()) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      try {
        final raw = await entity.readAsString(encoding: utf8);
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          projects.add(
            ReelProject.fromJson(Map<String, dynamic>.from(decoded)),
          );
        }
      } catch (_) {
        // Skip unreadable draft file safely.
      }
    }
    projects.sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
    return projects;
  }

  Future<ReelProject?> renameProject(String projectId, String newName) async {
    final existing = await loadProject(projectId);
    if (existing == null) return null;
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return existing;
    final updated = existing.copyWith(
      name: trimmed,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    await saveProject(updated);
    return updated;
  }

  Future<ReelProject?> duplicateProject(
    String projectId, {
    String? copySuffix,
  }) async {
    final existing = await loadProject(projectId);
    if (existing == null) return null;
    final now = DateTime.now().millisecondsSinceEpoch;
    final copy = existing.copyWith(
      id: 'proj_$now',
      name: '${existing.name} ${copySuffix ?? '(Copy)'}',
      createdAtMs: now,
      updatedAtMs: now,
      exportCount: 0,
    );
    await saveProject(copy);
    return copy;
  }

  Future<void> deleteProject(String projectId) async {
    final existing = await loadProject(projectId);
    final file = File(await projectFilePath(projectId));
    if (await file.exists()) {
      await file.delete();
    }
    final thumbPath = existing?.thumbnailPath;
    if (thumbPath != null && thumbPath.isNotEmpty) {
      final thumbFile = File(thumbPath);
      if (await thumbFile.exists()) {
        try {
          await thumbFile.delete();
        } catch (_) {}
      }
    }
  }

  Future<bool> isSourceVideoAccessible(ReelProject project) async {
    if (project.videoPath.trim().isEmpty) return false;
    return File(project.videoPath).exists();
  }

  /// Removes orphaned `reelssub_*` temp files older than 24 hours and any
  /// stale `*.tmp` staging files in the projects directory.
  Future<void> cleanupStaleTempFiles() async {
    try {
      final projDir = await _projectsDir();
      await for (final entity in projDir.list()) {
        if (entity is File && entity.path.endsWith('.tmp')) {
          try {
            await entity.delete();
          } catch (_) {}
        }
      }
    } catch (_) {}
    if (_rootDirProvider != null) return;
    try {
      final tempDir = await getTemporaryDirectory();
      final cutoff = DateTime.now().subtract(const Duration(hours: 24));
      await for (final entity in tempDir.list()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.isNotEmpty
            ? entity.uri.pathSegments.last
            : '';
        if (!name.startsWith('reelssub_') && !name.startsWith('ReelsSub_')) {
          continue;
        }
        final stat = await entity.stat();
        if (stat.modified.isBefore(cutoff)) {
          try {
            await entity.delete();
          } catch (_) {}
        }
      }
    } catch (_) {}
  }
}
