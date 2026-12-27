import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:hormone/core/models/course.dart';
import 'package:hormone/core/motion/app_motion.dart';
import 'package:hormone/core/theme/app_theme.dart';
import 'package:hormone/features/settings/application/section_times_provider.dart';
import 'week_view.dart';

const _dayLabels = ['一', '二', '三', '四', '五', '六', '日'];

/// 弹出课程详情底部弹层（课程表点击与搜索结果共用）。
///
/// [onJumpToWeek] 非空时额外显示「跳到本周」按钮（搜索场景跳转到该课所在周）。
void showCourseDetailSheet(
  BuildContext context,
  Course course,
  Map<int, SectionTime> sectionTimes, {
  VoidCallback? onJumpToWeek,
}) {
  final hostContext = context;
  final color = Color(course.colorValue);

  showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (ctx) {
      final theme = Theme.of(ctx);
      final palette = HormonePalette.of(ctx);
      final bannerInk = courseCardForegroundColor(color);
      final bannerGradient = harmonizedAccentGradient(
        color,
        brightness: theme.brightness,
        hueShift: 20,
      );

      final timeSummary =
          '周${_dayLabels[course.dayOfWeek - 1]} '
          '第${course.startSection}-${course.endSection}节'
          '${_formatSectionTime(course, sectionTimes)}';

      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 2, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── 顶部饱和渐变课程主横幅 ──
              StaggeredEntrance(
                index: 0,
                duration: const Duration(milliseconds: 260),
                offsetY: 10,
                child: Container(
                  width: double.infinity,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    gradient: bannerGradient,
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                        color: color.withAlpha(
                          theme.brightness == Brightness.dark ? 95 : 75,
                        ),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        right: -24,
                        top: -28,
                        child: Container(
                          width: 96,
                          height: 96,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withAlpha(28),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 36,
                        bottom: -36,
                        child: Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withAlpha(18),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              course.name,
                              style: theme.textTheme.titleLarge?.copyWith(
                                color: bannerInk,
                                height: 1.2,
                              ),
                            ),
                            if (course.weeks.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: bannerInk.withAlpha(30),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '共 ${course.weeks.length} 周 · 周${_dayLabels[course.dayOfWeek - 1]}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: bannerInk,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: kTabularFigures,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // ── 结构化课程元数据卡 ──
              StaggeredEntrance(
                index: 1,
                stepDelay: const Duration(milliseconds: 55),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: palette.surfaceSubtle.withAlpha(
                      theme.brightness == Brightness.dark ? 160 : 145,
                    ),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: palette.cardBorder),
                  ),
                  child: Column(
                    children: [
                      _DetailRow(
                        icon: Icons.schedule_rounded,
                        accent: color,
                        label: '时间',
                        value: timeSummary,
                        tabular: true,
                      ),
                      if (course.location != null &&
                          course.location!.trim().isNotEmpty) ...[
                        const Divider(height: 1),
                        _DetailRow(
                          icon: Icons.location_on_outlined,
                          accent: color,
                          label: '教室',
                          value: course.location!.trim(),
                        ),
                      ],
                      if (course.teacher != null &&
                          course.teacher!.trim().isNotEmpty) ...[
                        const Divider(height: 1),
                        _DetailRow(
                          icon: Icons.person_outline_rounded,
                          accent: color,
                          label: '教师',
                          value: course.teacher!.trim(),
                        ),
                      ],
                      const Divider(height: 1),
                      _DetailRow(
                        icon: Icons.date_range_outlined,
                        accent: color,
                        label: '周次',
                        value: '第 ${_formatWeeks(course.weeks)} 周',
                        tabular: true,
                      ),
                      if (course.notes != null &&
                          course.notes!.trim().isNotEmpty) ...[
                        const Divider(height: 1),
                        _DetailRow(
                          icon: Icons.notes_rounded,
                          accent: color,
                          label: '备注',
                          value: course.notes!.trim(),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),
              StaggeredEntrance(
                index: 2,
                stepDelay: const Duration(milliseconds: 55),
                child: Column(
                  children: [
                    if (onJumpToWeek != null) ...[
                      TactileBounce(
                        child: SizedBox(
                          width: double.infinity,
                          child: FilledButton.tonalIcon(
                            onPressed: () {
                              AppHaptics.confirm();
                              Navigator.of(ctx).pop();
                              onJumpToWeek();
                            },
                            icon: const Icon(Icons.today_outlined, size: 18),
                            label: const Text('跳到本周'),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: TactileBounce(
                            child: OutlinedButton.icon(
                              onPressed: () {
                                AppHaptics.tap();
                                Navigator.of(ctx).pop();
                                if (hostContext.mounted) {
                                  hostContext.push(
                                    '/course/edit',
                                    extra: 'copy:${course.id}',
                                  );
                                }
                              },
                              icon: const Icon(Icons.copy_rounded, size: 18),
                              label: const Text('复制课程'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TactileBounce(
                            child: FilledButton.icon(
                              onPressed: () {
                                AppHaptics.cardPress();
                                Navigator.of(ctx).pop();
                                if (hostContext.mounted) {
                                  hostContext.push(
                                    '/course/edit',
                                    extra: course.id,
                                  );
                                }
                              },
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              label: const Text('编辑课程'),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

String _formatWeeks(List<int> weeks) {
  if (weeks.isEmpty) return '无';
  final sorted = List<int>.from(weeks)..sort();
  final ranges = <String>[];
  var start = sorted.first;
  var end = sorted.first;
  for (var i = 1; i < sorted.length; i++) {
    if (sorted[i] == end + 1) {
      end = sorted[i];
    } else {
      ranges.add(start == end ? '$start' : '$start-$end');
      start = sorted[i];
      end = sorted[i];
    }
  }
  ranges.add(start == end ? '$start' : '$start-$end');
  return ranges.join(', ');
}

String _formatSectionTime(
  Course course,
  Map<int, SectionTime> sectionTimes,
) {
  final start = (course.startTime != null && course.startTime!.isNotEmpty)
      ? course.startTime!
      : (sectionTimes[course.startSection]?.startTime ?? '');
  final end = (course.endTime != null && course.endTime!.isNotEmpty)
      ? course.endTime!
      : (sectionTimes[course.endSection]?.endTime ?? '');
  if (start.isEmpty || end.isEmpty) return '';
  return ' ($start-$end)';
}

class _DetailRow extends StatelessWidget {
  final IconData icon;
  final Color accent;
  final String label;
  final String value;
  final bool tabular;

  const _DetailRow({
    required this.icon,
    required this.accent,
    required this.label,
    required this.value,
    this.tabular = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: accent),
          const SizedBox(width: 10),
          SizedBox(
            width: 38,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
                fontFeatures: tabular ? kTabularFigures : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
