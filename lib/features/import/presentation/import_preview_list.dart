import 'package:flutter/material.dart';

import 'package:hormone/core/motion/app_motion.dart';
import 'package:hormone/core/theme/app_theme.dart';
import 'package:hormone/features/import/domain/import_course.dart';

/// 共享的导入预览列表：按星期分组，支持勾选与时间冲突标红。
///
/// 供文件导入（import_screen）与 WebView 教务导入共用，保证两个入口的
/// 预览交互一致。顶部的「共 N 门」「全选」等操作条由各页面自行渲染，
/// 这里只负责分组列表本体。
class ImportPreviewList extends StatelessWidget {
  final List<ImportCourse> courses;
  final Set<String> conflictedNames;

  /// 若提供精确下标集合，则优先按条目下标高亮冲突，避免同名不同时段课程被误标红。
  final Set<int>? conflictedIndices;
  final void Function(int index) onToggle;

  const ImportPreviewList({
    super.key,
    required this.courses,
    this.conflictedNames = const {},
    this.conflictedIndices,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (courses.isEmpty) {
      return Center(
        child: Text('没有课程', style: theme.textTheme.bodyMedium),
      );
    }

    // 按星期分组，组内按起始节次排序，方便扫读。
    final grouped = <int, List<int>>{};
    for (var i = 0; i < courses.length; i++) {
      grouped.putIfAbsent(courses[i].dayOfWeek, () => []).add(i);
    }
    for (final indices in grouped.values) {
      indices.sort(
        (a, b) => courses[a].startSection.compareTo(courses[b].startSection),
      );
    }
    final sortedDays = grouped.keys.toList()..sort();

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(0, 8, 0, 88),
      itemCount: sortedDays.length,
      itemBuilder: (context, dayIdx) {
        final day = sortedDays[dayIdx];
        final indices = grouped[day]!;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
                child: Row(
                  children: [
                    Text(
                      _dayLabel(day),
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${indices.length} 门',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontFeatures: kTabularFigures,
                      ),
                    ),
                  ],
                ),
              ),
              ...indices.map((i) {
                final c = courses[i];
                final isConflicted = conflictedIndices != null
                    ? conflictedIndices!.contains(i)
                    : conflictedNames.contains(c.name);
                return ImportCoursePreviewTile(
                  course: c,
                  selected: c.selected,
                  conflicted: isConflicted,
                  onTap: () => onToggle(i),
                );
              }),
            ],
          ),
        );
      },
    );
  }

  static String _dayLabel(int day) {
    const labels = ['一', '二', '三', '四', '五', '六', '日'];
    return day >= 1 && day <= 7 ? '周${labels[day - 1]}' : '未知';
  }
}

/// 顶部的时间冲突提示条。传入冲突的课程名称集合，可为空（不显示）。
class ImportConflictBanner extends StatelessWidget {
  final Set<String> names;
  final String reason;

  const ImportConflictBanner({
    super.key,
    required this.names,
    this.reason = '同日同时段重叠',
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(14, 8, 14, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            Icons.warning_amber_rounded,
            size: 18,
            color: theme.colorScheme.error,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '时间冲突：${names.join('、')}（$reason）',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 单条导入课程预览项（勾选 + 冲突标红）。
class ImportCoursePreviewTile extends StatelessWidget {
  final ImportCourse course;
  final bool selected;
  final bool conflicted;
  final VoidCallback onTap;

  const ImportCoursePreviewTile({
    super.key,
    required this.course,
    required this.selected,
    this.conflicted = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);
    final borderColor = conflicted
        ? theme.colorScheme.error
        : selected
            ? theme.colorScheme.primary
            : palette.cardBorder;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.5),
      child: TactileBounce(
        child: Material(
          color: selected
              ? theme.colorScheme.primaryContainer.withAlpha(
                  theme.brightness == Brightness.dark ? 75 : 95,
                )
              : theme.colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
            side: BorderSide(
              color: borderColor,
              width: conflicted || selected ? 1.4 : 0.9,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              AppHaptics.tap();
              onTap();
            },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              children: [
                Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 21,
                  color: selected
                      ? theme.colorScheme.primary
                      : theme.colorScheme.outline,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        course.name,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        [
                          course.sectionLabel,
                          course.weekLabel,
                          if (course.location != null) course.location!,
                          if (course.teacher != null) course.teacher!,
                        ].join('  ·  '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                          fontFeatures: kTabularFigures,
                        ),
                      ),
                    ],
                  ),
                ),
                if (conflicted)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Icon(
                      Icons.warning_amber_rounded,
                      size: 18,
                      color: theme.colorScheme.error,
                    ),
                  ),
              ],
            ),
          ),
        ),
        ),
      ),
    );
  }
}
