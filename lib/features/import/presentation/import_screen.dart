import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hormone/core/models/course.dart';
import 'package:hormone/core/motion/app_motion.dart';
import 'package:hormone/core/theme/app_theme.dart';
import 'package:hormone/data/providers/database_providers.dart';
import 'package:hormone/features/import/application/import_provider.dart';
import 'package:hormone/features/import/domain/import_course.dart';
import 'package:hormone/features/semester/application/semester_providers.dart';
import 'import_confirm_dialog.dart';
import 'import_preview_list.dart';

/// 课程导入页。
/// 流程：选择文件 → 解析 → 预览勾选 → 确认导入。
class ImportScreen extends ConsumerWidget {
  const ImportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(importProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('导入课程'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: _buildBody(context, ref, state, theme),
      floatingActionButton: _buildFab(context, ref, state),
    );
  }

  Widget _buildBody(
    BuildContext context,
    WidgetRef ref,
    ImportState state,
    ThemeData theme,
  ) {
    switch (state.status) {
      case ImportStatus.idle:
      case ImportStatus.picking:
        return _IdleView(
          busy: state.status == ImportStatus.picking,
          onPick: () => ref.read(importProvider.notifier).pickAndParse(),
        );
      case ImportStatus.parsing:
      case ImportStatus.importing:
        return const Center(child: CircularProgressIndicator());
      case ImportStatus.preview:
        return _PreviewList(state: state);
      case ImportStatus.done:
        return _DoneView(
          count: state.importedCount,
          mode: state.mode,
          onDone: () => Navigator.of(context).pop(),
        );
      case ImportStatus.error:
        return _ErrorView(
          message: state.errorMessage ?? '未知错误',
          onRetry: () => ref.read(importProvider.notifier).reset(),
        );
    }
  }

  Widget? _buildFab(
    BuildContext context,
    WidgetRef ref,
    ImportState state,
  ) {
    if (state.status != ImportStatus.preview) return null;
    final notifier = ref.read(importProvider.notifier);
    return FloatingActionButton.extended(
      onPressed: state.selectedCount > 0
          ? () => _confirmAndImport(context, ref, state, notifier)
          : null,
      icon: const Icon(Icons.download_done_rounded),
      label: Text('导入 ${state.selectedCount} 门'),
    );
  }

  /// 二次确认后再执行导入（替换/合并均需确认）。
  Future<void> _confirmAndImport(
    BuildContext context,
    WidgetRef ref,
    ImportState state,
    ImportNotifier notifier,
  ) async {
    final existing = await _existingCourseCount(ref);
    if (!context.mounted) return;
    final ok = await showImportConfirmDialog(
      context,
      mode: state.mode,
      importCount: state.selectedCount,
      existingCount: existing,
    );
    if (ok) await notifier.confirmImport();
  }
}

/// 当前激活学期已有的课程数（用于确认弹窗展示）。
Future<int> _existingCourseCount(WidgetRef ref) async {
  final repo = ref.read(courseRepositoryProvider);
  final semester =
      await ref.read(semesterRepositoryProvider).getActiveSemester();
  if (semester == null) return 0;
  return (await repo.getCourses(semester.id)).length;
}

/// 空闲/选择文件视图。
class _IdleView extends StatelessWidget {
  final bool busy;
  final VoidCallback onPick;

  const _IdleView({required this.busy, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: StaggeredEntrance(
          duration: const Duration(milliseconds: 340),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 78,
                height: 78,
                decoration: BoxDecoration(
                  gradient: harmonizedAccentGradient(
                    theme.colorScheme.primary,
                    brightness: theme.brightness,
                    hueShift: 22,
                  ),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: theme.colorScheme.primary.withAlpha(80),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Icon(
                  Icons.file_upload_outlined,
                  size: 38,
                  color: theme.colorScheme.onPrimary,
                ),
              ),
              const SizedBox(height: 22),
              Text('从文件导入课程', style: theme.textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(
                '支持 .ics（日历导出）与 .json（课程模板）。',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              TactileBounce(
                child: FilledButton.icon(
                  onPressed: busy
                      ? null
                      : () {
                          AppHaptics.cardPress();
                          onPick();
                        },
                  icon: busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.folder_open_rounded),
                  label: Text(busy ? '请选择文件…' : '选择文件'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 解析后的预览列表，可逐条勾选。
class _PreviewList extends ConsumerWidget {
  final ImportState state;

  const _PreviewList({required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final notifier = ref.read(importProvider.notifier);
    // 合并模式需要与现有课表比对冲突；替换模式会清空现有课表，无意义。
    final existingCourses = state.mode == ImportMode.merge
        ? ref.watch(scheduleCoursesProvider).valueOrNull ?? const <Course>[]
        : const <Course>[];

    // 内部 pairwise 冲突 +（合并模式下）与现有课表的冲突。
    final (conflictIndices, conflictNames) =
        _findConflicts(state, existingCourses);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 12, 4),
          child: Row(
            children: [
              Text(
                '共解析 ${state.courses.length} 门',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontFeatures: kTabularFigures,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => notifier.setAllSelected(true),
                child: const Text('全选'),
              ),
              TextButton(
                onPressed: () => notifier.setAllSelected(false),
                child: const Text('全不选'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<ImportMode>(
              segments: const [
                ButtonSegment(
                  value: ImportMode.replace,
                  icon: Icon(Icons.restart_alt, size: 18),
                  label: Text('替换'),
                ),
                ButtonSegment(
                  value: ImportMode.merge,
                  icon: Icon(Icons.library_add_outlined, size: 18),
                  label: Text('合并'),
                ),
              ],
              selected: {state.mode},
              showSelectedIcon: false,
              onSelectionChanged: (s) => notifier.setMode(s.first),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          margin: const EdgeInsets.symmetric(horizontal: 14),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: theme.colorScheme.secondaryContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            state.mode == ImportMode.merge
                ? '合并模式：保留现有课表，追加所选课程。'
                : '替换模式：所选课程将替换当前学期的原有课表。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSecondaryContainer,
            ),
          ),
        ),
        if (conflictNames.isNotEmpty)
          ImportConflictBanner(
            names: conflictNames,
            reason: state.mode == ImportMode.merge
                ? '与现有课程或彼此同时段重叠'
                : '所选课程彼此同时段重叠',
          ),
        const SizedBox(height: 6),
        const Divider(height: 1),
        Expanded(
          child: ImportPreviewList(
            courses: state.courses,
            conflictedNames: conflictNames,
            conflictedIndices: conflictIndices,
            onToggle: (i) => notifier.toggleSelected(i),
          ),
        ),
      ],
    );
  }

  /// 返回存在时间冲突的课程下标集合与名称集合（精准标红，不误伤同名课程）。
  (Set<int>, Set<String>) _findConflicts(
    ImportState state,
    List<Course> existingCourses,
  ) {
    final indices = <int>{};
    final names = <String>{};
    final selectedIdx = [
      for (var i = 0; i < state.courses.length; i++)
        if (state.courses[i].selected) i,
    ];
    for (var a = 0; a < selectedIdx.length; a++) {
      final ia = selectedIdx[a];
      final ca = state.courses[ia];
      for (var b = a + 1; b < selectedIdx.length; b++) {
        final ib = selectedIdx[b];
        final cb = state.courses[ib];
        if (coursesConflict(ca, cb)) {
          indices
            ..add(ia)
            ..add(ib);
          names
            ..add(ca.name)
            ..add(cb.name);
        }
      }
      for (final e in existingCourses) {
        if (conflictsWithCourse(ca, e)) {
          indices.add(ia);
          names.add(ca.name);
        }
      }
    }
    return (indices, names);
  }
}

class _DoneView extends StatelessWidget {
  final int count;
  final ImportMode mode;
  final VoidCallback onDone;

  const _DoneView({
    required this.count,
    required this.mode,
    required this.onDone,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary = mode == ImportMode.merge
        ? '已追加导入 $count 门课程'
        : '已用 $count 门课程替换当前课表';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: StaggeredEntrance(
          duration: const Duration(milliseconds: 420),
          beginScale: 0.78,
          curve: Curves.easeOutBack,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 82,
                height: 82,
                decoration: BoxDecoration(
                  gradient: harmonizedAccentGradient(
                    AppColors.success,
                    brightness: theme.brightness,
                    hueShift: 18,
                  ),
                  borderRadius: BorderRadius.circular(26),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.success.withAlpha(90),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.check_rounded,
                  size: 44,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 22),
              Text(
                summary,
                style: theme.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              TactileBounce(
                child: FilledButton(
                  onPressed: () {
                    AppHaptics.confirm();
                    onDone();
                  },
                  child: const Text('完成'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorView({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: theme.colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Icon(
                Icons.error_outline_rounded,
                size: 40,
                color: theme.colorScheme.error,
              ),
            ),
            const SizedBox(height: 22),
            Text('导入失败', style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              message,
              style: theme.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton(onPressed: onRetry, child: const Text('返回')),
          ],
        ),
      ),
    );
  }
}
