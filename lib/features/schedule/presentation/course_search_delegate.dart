import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hormone/core/models/course.dart';
import 'package:hormone/core/motion/app_motion.dart';
import 'package:hormone/core/theme/app_theme.dart';
import 'package:hormone/features/schedule/domain/schedule_helpers.dart';
import 'package:hormone/features/semester/application/semester_providers.dart';

/// 课程搜索：按名称/教师/教室模糊匹配激活学期全部课程。
/// 返回选中课程（null 表示取消搜索），由调用方决定后续动作。
class CourseSearchDelegate extends SearchDelegate<Course?> {
  final WidgetRef _ref;

  CourseSearchDelegate(this._ref);

  @override
  String get searchFieldLabel => '搜索课程名称 / 教师 / 教室';

  @override
  ThemeData appBarTheme(BuildContext context) {
    final theme = Theme.of(context);
    return theme.copyWith(
      appBarTheme: theme.appBarTheme.copyWith(
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        filled: false,
        hintStyle: theme.textTheme.bodyLarge?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  @override
  List<Widget>? buildActions(BuildContext context) => [
        if (query.isNotEmpty)
          IconButton(
            icon: const Icon(Icons.clear_rounded),
            tooltip: '清空',
            onPressed: () {
              query = '';
              showSuggestions(context);
            },
          ),
      ];

  @override
  Widget? buildLeading(BuildContext context) => IconButton(
        icon: const Icon(Icons.arrow_back),
        tooltip: '返回',
        onPressed: () => close(context, null),
      );

  List<Course> _allCourses() =>
      _ref.read(scheduleCoursesProvider).value ?? const <Course>[];

  Widget _buildCourseList(BuildContext context) {
    final theme = Theme.of(context);
    final all = _allCourses();
    if (all.isEmpty) {
      return const _EmptyHint(
        icon: Icons.calendar_today_outlined,
        title: '当前学期还没有课程',
        subtitle: '导入或添加课程后即可在这里快速检索',
      );
    }

    final trimmed = query.trim();
    final results = trimmed.isEmpty ? all : filterCourses(all, trimmed);
    if (results.isEmpty) {
      return _EmptyHint(
        icon: Icons.search_off_rounded,
        title: '没有匹配的课程',
        subtitle: '换一个课程名、教师或教室关键词试试',
        key: ValueKey('empty-$trimmed'),
      );
    }

    final headerText = trimmed.isEmpty
        ? '本学期全部课程（${results.length}）'
        : '找到 ${results.length} 门匹配课程';

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
      itemCount: results.length + 1,
      separatorBuilder: (_, index) =>
          SizedBox(height: index == 0 ? 10 : 8),
      itemBuilder: (context, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(
              headerText,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontFeatures: kTabularFigures,
              ),
            ),
          );
        }
        final course = results[i - 1];
        return StaggeredEntrance(
          index: i - 1,
          stepDelay: const Duration(milliseconds: 26),
          child: _ResultTile(
            course: course,
            onTap: () {
              AppHaptics.cardPress();
              close(context, course);
            },
          ),
        );
      },
    );
  }

  @override
  Widget buildSuggestions(BuildContext context) => _buildCourseList(context);

  @override
  Widget buildResults(BuildContext context) => _buildCourseList(context);
}

class _ResultTile extends StatelessWidget {
  final Course course;
  final VoidCallback onTap;

  const _ResultTile({required this.course, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);
    final accent = Color(course.colorValue);

    final meta = [
      '周${_dayLabels[course.dayOfWeek - 1]} 第${course.startSection}-${course.endSection}节',
      if (course.location != null && course.location!.trim().isNotEmpty)
        course.location!.trim(),
      if (course.teacher != null && course.teacher!.trim().isNotEmpty)
        course.teacher!.trim(),
    ];

    return TactileBounce(
      child: Material(
        color: theme.colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: palette.cardBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 4,
                  height: 36,
                  decoration: BoxDecoration(
                    gradient: harmonizedAccentGradient(
                      accent,
                      brightness: theme.brightness,
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      course.name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      meta.join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFeatures: kTabularFigures,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

const _dayLabels = ['一', '二', '三', '四', '五', '六', '日'];

class _EmptyHint extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _EmptyHint({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: palette.surfaceSubtle,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(icon, size: 28, color: theme.colorScheme.primary),
            ),
            const SizedBox(height: 14),
            Text(title, style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
