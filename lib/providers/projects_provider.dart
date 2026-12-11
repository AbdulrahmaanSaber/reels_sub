import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reels_sub/models/reel_project.dart';
import 'package:reels_sub/services/project_storage_service.dart';

@immutable
class ProjectsState {
  const ProjectsState({
    this.projects = const [],
    this.isLoading = false,
  });

  final List<ReelProject> projects;
  final bool isLoading;

  ProjectsState copyWith({
    List<ReelProject>? projects,
    bool? isLoading,
  }) {
    return ProjectsState(
      projects: projects ?? this.projects,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

class ProjectsNotifier extends Notifier<ProjectsState> {
  final ProjectStorageService _storage = ProjectStorageService();

  ProjectStorageService get storage => _storage;

  @override
  ProjectsState build() {
    Future.microtask(refresh);
    return const ProjectsState(isLoading: true);
  }

  Future<void> refresh() async {
    try {
      final list = await _storage.listProjects();
      state = ProjectsState(projects: list, isLoading: false);
    } catch (_) {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<void> saveAndRefresh(ReelProject project) async {
    await _storage.saveProject(project);
    await refresh();
  }

  Future<void> renameProject(String projectId, String newName) async {
    await _storage.renameProject(projectId, newName);
    await refresh();
  }

  Future<ReelProject?> duplicateProject(
    String projectId, {
    String? copySuffix,
  }) async {
    final copy =
        await _storage.duplicateProject(projectId, copySuffix: copySuffix);
    await refresh();
    return copy;
  }

  Future<void> deleteProject(String projectId) async {
    await _storage.deleteProject(projectId);
    await refresh();
  }
}

final projectsProvider = NotifierProvider<ProjectsNotifier, ProjectsState>(
  ProjectsNotifier.new,
);
