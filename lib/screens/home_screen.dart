import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:reels_sub/l10n/app_localizations.dart';
import 'package:reels_sub/models/reel_project.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/providers/brand_kits_provider.dart';
import 'package:reels_sub/providers/editor_provider.dart';
import 'package:reels_sub/providers/projects_provider.dart';
import 'package:reels_sub/providers/settings_provider.dart';
import 'package:reels_sub/providers/templates_provider.dart';
import 'package:reels_sub/screens/editor_screen.dart';
import 'package:reels_sub/services/settings_service.dart';
import 'package:reels_sub/widgets/brand_kit_manager_sheet.dart';
import 'package:reels_sub/widgets/personal_dictionary_sheet.dart';
import 'package:reels_sub/widgets/settings_dialog.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  bool _isPicking = false;

  Future<String?> _pickVideoPath() async {
    final picked = await FilePicker.pickFile(type: FileType.video);
    if (picked == null) return null;

    var resolvedPath = picked.path;
    if (resolvedPath == null) {
      final bytes = await picked.readAsBytes();
      final tempDir = await getTemporaryDirectory();
      final tempFile = File('${tempDir.path}/${picked.name}');
      await tempFile.writeAsBytes(bytes, flush: true);
      resolvedPath = tempFile.path;
    }
    return resolvedPath;
  }

  Future<void> _startNewVideo() async {
    if (_isPicking) return;
    setState(() => _isPicking = true);
    try {
      final resolvedPath = await _pickVideoPath();
      if (resolvedPath == null) return;

      final defaultKit = ref.read(brandKitsProvider).defaultKit;
      await ref.read(editorProvider.notifier).loadVideo(
            resolvedPath,
            defaultBrandKit: defaultKit,
          );
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const EditorScreen()),
      );
      ref.read(projectsProvider.notifier).refresh();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open video: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isPicking = false);
      }
    }
  }

  Future<void> _openExistingProject(
    ReelProject project, {
    bool openExportAfter = false,
  }) async {
    final exists =
        project.videoPath.isNotEmpty && await File(project.videoPath).exists();
    if (!exists) {
      if (!mounted) return;
      final action = await showDialog<String>(
        context: context,
        builder: (ctx) {
          final l10n = ctx.l10n;
          return AlertDialog(
            title: Text(l10n.missingVideoTitle),
            content: Text(l10n.missingVideoBody),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'delete'),
                child: Text(
                  l10n.delete,
                  style: const TextStyle(color: Colors.redAccent),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(l10n.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, 'relink'),
                child: Text(l10n.relinkVideo),
              ),
            ],
          );
        },
      );
      if (action == 'delete') {
        await ref.read(projectsProvider.notifier).deleteProject(project.id);
        return;
      }
      if (action != 'relink') return;

      final newPath = await _pickVideoPath();
      if (newPath == null) return;
      await ref.read(editorProvider.notifier).openProject(project);
      await ref.read(editorProvider.notifier).relinkVideo(newPath);
    } else {
      await ref.read(editorProvider.notifier).openProject(project);
    }

    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EditorScreen(autoOpenExport: openExportAfter),
      ),
    );
    ref.read(projectsProvider.notifier).refresh();
  }

  Future<void> _renameProjectDialog(ReelProject project) async {
    final l10n = context.l10n;
    final ctrl = TextEditingController(text: project.name);
    final nextName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.rename),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: Text(l10n.save),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (nextName != null && nextName.trim().isNotEmpty) {
      await ref
          .read(projectsProvider.notifier)
          .renameProject(project.id, nextName);
    }
  }

  void _openSettings() {
    showDialog<void>(
      context: context,
      builder: (_) => const SettingsDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final settings = ref.watch(settingsProvider);
    final projectsState = ref.watch(projectsProvider);
    final tplState = ref.watch(templatesProvider);
    final brandState = ref.watch(brandKitsProvider);

    final favAndRecentPresets = <SubtitleStylePreset>[];
    for (final id in [...tplState.favoriteIds, ...tplState.recentIds]) {
      final p = SubtitleStylePreset.fromId(id);
      if (p != null && !favAndRecentPresets.contains(p)) {
        favAndRecentPresets.add(p);
      }
    }
    if (favAndRecentPresets.isEmpty) {
      favAndRecentPresets.addAll(const [
        SubtitleStylePreset.orangeStickerPop,
        SubtitleStylePreset.goldenKaraokeFocus,
        SubtitleStylePreset.commercialPriceImpact,
      ]);
    }

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .primary
                    .withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.subtitles,
                size: 20,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(width: 8),
            const Text(
              'ReelsSub',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 19),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              final next = settings.language == AppLanguage.ar
                  ? AppLanguage.en
                  : AppLanguage.ar;
              ref.read(settingsProvider.notifier).updateLanguage(next);
            },
            child: Text(
              l10n.isArabic ? 'EN' : 'عربي',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          IconButton(
            tooltip: l10n.settings,
            icon: const Icon(Icons.settings_outlined),
            onPressed: _openSettings,
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref.read(projectsProvider.notifier).refresh(),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Primary Hero CTA Card
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Theme.of(context)
                          .colorScheme
                          .primaryContainer
                          .withValues(alpha: 0.75),
                      Theme.of(context).colorScheme.surfaceContainerHighest,
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l10n.isArabic
                          ? 'فيديوهات ريلز احترافية بالعامية المصرية'
                          : 'Egyptian Arabic Commercial Reels Studio',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      l10n.isArabic
                          ? 'اختر فيديو، طلع الترجمة بدقة، اختار قالب محل جاهز، وصدّر مباشرة.'
                          : 'Pick a reel, generate accurate captions, apply a commercial template, and export.',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      height: 52,
                      child: FilledButton.icon(
                        onPressed: _isPicking ? null : _startNewVideo,
                        icon: _isPicking
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.add_circle_outline, size: 22),
                        label: Text(
                          l10n.newVideo,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          ActionChip(
                            avatar: const Icon(Icons.storefront, size: 16),
                            label: Text(
                              brandState.defaultKit != null
                                  ? '${l10n.brandKits}: ${brandState.defaultKit!.name}'
                                  : l10n.brandKits,
                              style: const TextStyle(fontSize: 12),
                            ),
                            onPressed: () => showBrandKitManagerSheet(context),
                          ),
                          const SizedBox(width: 8),
                          ActionChip(
                            avatar: const Icon(Icons.menu_book, size: 16),
                            label: Text(
                              l10n.personalDictionary,
                              style: const TextStyle(fontSize: 12),
                            ),
                            onPressed: () => showPersonalDictionarySheet(context),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // Favorite & Recently Used Templates Strip
              Text(
                tplState.favoriteIds.isNotEmpty
                    ? l10n.favoriteTemplates
                    : l10n.recentTemplates,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 68,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: favAndRecentPresets.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final p = favAndRecentPresets[index];
                    final isDefault = settings.lastCaptionPresetId == p.id;
                    return InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => ref
                          .read(settingsProvider.notifier)
                          .saveSettings(lastCaptionPresetId: p.id),
                      child: Container(
                        width: 144,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isDefault
                                ? Theme.of(context).colorScheme.primary
                                : Colors.white12,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  backgroundColor: Color(p.textColorArgb),
                                  radius: 6,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    l10n.isArabic ? p.labelAr : p.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const Spacer(),
                            Text(
                              p.font.displayName,
                              style: const TextStyle(
                                fontSize: 10.5,
                                color: Colors.white60,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 20),

              // Projects List
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    l10n.myProjects,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (projectsState.isLoading)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              if (!projectsState.isLoading && projectsState.projects.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      l10n.noProjectsYet,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white60),
                    ),
                  ),
                )
              else
                ...projectsState.projects.map(
                  (project) => _ProjectCard(
                    project: project,
                    onTap: () => _openExistingProject(project),
                    onMenuAction: (action) async {
                      switch (action) {
                        case 'resume':
                          await _openExistingProject(project);
                          break;
                        case 'reexport':
                          await _openExistingProject(
                            project,
                            openExportAfter: true,
                          );
                          break;
                        case 'rename':
                          await _renameProjectDialog(project);
                          break;
                        case 'duplicate':
                          await ref
                              .read(projectsProvider.notifier)
                              .duplicateProject(
                                project.id,
                                copySuffix: l10n.isArabic ? '(نسخة)' : '(Copy)',
                              );
                          break;
                        case 'delete':
                          await ref
                              .read(projectsProvider.notifier)
                              .deleteProject(project.id);
                          break;
                      }
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({
    required this.project,
    required this.onTap,
    required this.onMenuAction,
  });

  final ReelProject project;
  final VoidCallback onTap;
  final ValueChanged<String> onMenuAction;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final hasThumb = project.thumbnailPath != null &&
        File(project.thumbnailPath!).existsSync();
    final updatedDt =
        DateTime.fromMillisecondsSinceEpoch(project.updatedAtMs);
    final dateStr =
        '${updatedDt.month}/${updatedDt.day} ${updatedDt.hour.toString().padLeft(2, '0')}:${updatedDt.minute.toString().padLeft(2, '0')}';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 58,
                  height: 76,
                  child: hasThumb
                      ? Image.file(
                          File(project.thumbnailPath!),
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => _placeholderThumb(context),
                        )
                      : _placeholderThumb(context),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      project.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_fmtDur(project.durationSeconds)} • ${project.blocks.length} ${l10n.isArabic ? 'جمل' : 'blocks'} • $dateStr',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Colors.white60,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: project.isExported
                            ? const Color(0xFF00E676).withValues(alpha: 0.16)
                            : Colors.amberAccent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        project.isExported ? l10n.exported : l10n.drafts,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: project.isExported
                              ? const Color(0xFF00E676)
                              : Colors.amberAccent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                onSelected: onMenuAction,
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'resume',
                    child: Text(l10n.resumeProject),
                  ),
                  PopupMenuItem(
                    value: 'reexport',
                    child: Text(l10n.reExport),
                  ),
                  PopupMenuItem(
                    value: 'rename',
                    child: Text(l10n.rename),
                  ),
                  PopupMenuItem(
                    value: 'duplicate',
                    child: Text(l10n.duplicate),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      l10n.delete,
                      style: const TextStyle(color: Colors.redAccent),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _placeholderThumb(BuildContext context) {
    return Container(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: const Icon(Icons.movie_outlined, color: Colors.white38),
    );
  }

  String _fmtDur(double sec) {
    final safe = sec < 0 ? 0.0 : sec;
    final mins = safe ~/ 60;
    final rem = (safe % 60).floor();
    return '${mins.toString().padLeft(2, '0')}:${rem.toString().padLeft(2, '0')}';
  }
}
