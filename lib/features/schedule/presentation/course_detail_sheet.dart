import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:hormone/core/models/course.dart';
import 'package:hormone/core/motion/app_motion.dart';
import 'package:hormone/core/theme/app_theme.dart';
import 'package:hormone/features/settings/application/section_times_provider.dart';

const _dayLabels = ['一', '二', '三', '四', '五', '六', '日'];

/// 弹出课程详情底部弹层（课程表点击与搜索结果共用）。
///
/// 采用素纸留白与调和色条，去掉装饰渐变与投影，让时间、教室与周次一目了然。
void showCourseDetailSheet(
  BuildContext context,
  Course course,
  Map<int, SectionTime> sectionTimes, {
  VoidCallback? onJumpToWeek,
}) {
  final hostContext = context;

  showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (ctx) {
      final theme = Theme.of(ctx);
      final palette = HormonePalette.of(ctx);
      final accent = harmonizeCourseAccent(
        Color(course.colorValue),
        theme.brightness,
      );

      final timeSummary =
          '周${_dayLabels[course.dayOfWeek - 1]} '
          '第${course.startSection}-${course.endSection}节'
          '${_formatSectionTime(course, sectionTimes)}';

      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── 素雅标题区（纯色调和竖条 + 清晰文字层级） ──
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 4,
                    height: 40,
                    margin: const EdgeInsets.only(top: 2),
                    decoration: BoxDecoration(
                      color: accent,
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
                          style: theme.textTheme.titleLarge?.copyWith(
                            height: 1.2,
                          ),
                        ),
                        if (course.weeks.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            '周${_dayLabels[course.dayOfWeek - 1]} · 共 ${course.weeks.length} 周',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontFeatures: kTabularFigures,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // ── 结构化信息列表 ──
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: palette.surfaceSubtle.withAlpha(
                    theme.brightness == Brightness.dark ? 150 : 120,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: palette.cardBorder, width: 0.8),
                ),
                child: Column(
                  children: [
                    _DetailRow(
                      icon: Icons.schedule_outlined,
                      label: '时间',
                      value: timeSummary,
                      tabular: true,
                    ),
                    if (course.location != null &&
                        course.location!.trim().isNotEmpty) ...[
                      const Divider(height: 1),
                      _DetailRow(
                        icon: Icons.location_on_outlined,
                        label: '教室',
                        value: course.location!.trim(),
                      ),
                    ],
                    if (course.teacher != null &&
                        course.teacher!.trim().isNotEmpty) ...[
                      const Divider(height: 1),
                      _DetailRow(
                        icon: Icons.person_outline_rounded,
                        label: '教师',
                        value: course.teacher!.trim(),
                      ),
                    ],
                    const Divider(height: 1),
                    _DetailRow(
                      icon: Icons.date_range_outlined,
                      label: '周次',
                      value: '第 ${_formatWeeks(course.weeks)} 周',
                      tabular: true,
                    ),
                    if (course.notes != null &&
                        course.notes!.trim().isNotEmpty) ...[
                      const Divider(height: 1),
                      _DetailRow(
                        icon: Icons.notes_rounded,
                        label: '备注',
                        value: course.notes!.trim(),
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 16),
              if (onJumpToWeek != null) ...[
                TactileBounce(
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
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
                        icon: const Icon(Icons.copy_outlined, size: 17),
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
                            hostContext.push('/course/edit', extra: course.id);
                          }
                        },
                        icon: const Icon(Icons.edit_outlined, size: 17),
                        label: const Text('编辑课程'),
                      ),
                    ),
                  ),
                ],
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
  final String label;
  final String value;
  final bool tabular;

  const _DetailRow({
    required this.icon,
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
          Icon(icon, size: 17, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 10),
          SizedBox(
            width: 38,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontFeatures: tabular ? kTabularFigures : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
