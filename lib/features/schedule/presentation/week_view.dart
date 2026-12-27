import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:hormone/core/models/course.dart';
import 'package:hormone/core/motion/app_motion.dart';
import 'package:hormone/core/theme/app_theme.dart';
import 'package:hormone/core/utils/week_calculator.dart';
import 'package:hormone/features/course/application/course_form_provider.dart';
import 'package:hormone/features/schedule/domain/schedule_helpers.dart';
import 'package:hormone/features/semester/application/semester_providers.dart';
import 'package:hormone/features/settings/application/section_times_provider.dart';
import '../application/schedule_providers.dart';
import 'course_detail_sheet.dart';

/// 每节高度（px）。16 节约 896px，超出屏幕时网格区可纵向滚动。
const double _sectionHeight = 56.0;

/// 卡片与节格之间的留白。
const double _cardInset = 3.0;

/// 冲突并排卡片之间的横向间距。
const double _conflictGap = 2.0;

/// 左侧时间轴宽度（与无障碍及滚动测试契约保持一致）。
const double _timeAxisWidth = 40.0;

/// 周视图课程表：固定星期表头 + 左侧节次时间轴 + 7 天素纸方格网。
///
/// 采用极简手账/方格纸结构：低饱和调和课程块、午休/晚休时段细线、
/// 当日赤陶朱印实时时间线、冲突课程并排与空白格轻点快捷加课。
class WeekView extends ConsumerStatefulWidget {
  final int selectedWeek;
  final VoidCallback? onImport;
  final VoidCallback? onWebViewImport;

  const WeekView({
    super.key,
    required this.selectedWeek,
    this.onImport,
    this.onWebViewImport,
  });

  static const _dayLabels = ['一', '二', '三', '四', '五', '六', '日'];

  @override
  ConsumerState<WeekView> createState() => _WeekViewState();
}

class _WeekViewState extends ConsumerState<WeekView> {
  Timer? _minuteTicker;
  DateTime _clockNow = DateTime.now();

  /// 当前点选中的空白格 `(dayOfWeek, section)`，再点一次或长按即可快捷预填加课。
  (int, int)? _selectedEmptySlot;

  @override
  void initState() {
    super.initState();
    _minuteTicker = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) {
        setState(() => _clockNow = DateTime.now());
      }
    });
  }

  @override
  void dispose() {
    _minuteTicker?.cancel();
    super.dispose();
  }

  void _openQuickAdd(int day, int section, int maxSections) {
    AppHaptics.longPress();
    if (_selectedEmptySlot != null) {
      setState(() => _selectedEmptySlot = null);
    }
    final endSection = math.min(section + 1, maxSections);
    context.push(
      '/course/edit',
      extra: CourseQuickCreateDraft(
        dayOfWeek: day,
        startSection: section,
        endSection: endSection,
      ),
    );
  }

  void _handleEmptySlotTap(int day, int section, int maxSections) {
    if (_selectedEmptySlot == (day, section)) {
      _openQuickAdd(day, section, maxSections);
      return;
    }
    AppHaptics.tap();
    setState(() => _selectedEmptySlot = (day, section));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);
    final coursesAsync = ref.watch(scheduleCoursesProvider);
    final sectionTimes = ref.watch(sectionTimesProvider);
    final todayDate = ref.watch(scheduleDateProvider);
    final liveNow = DateTime(
      todayDate.year,
      todayDate.month,
      todayDate.day,
      _clockNow.hour,
      _clockNow.minute,
    );
    final todayWeekday = todayDate.weekday; // 1..7

    final sectionHeight = _sectionHeight *
        (MediaQuery.textScalerOf(context).scale(12) / 12).clamp(1.0, 1.6);

    final semester = ref.watch(activeSemesterProvider).valueOrNull;
    final semesterStart = semester?.scheduleStart(todayDate);
    final currentWeek = semesterStart != null
        ? computeCurrentWeek(semesterStart, todayDate)
        : 0;
    final isCurrentWeek =
        currentWeek > 0 && currentWeek == widget.selectedWeek;

    final periodBreaks = findPeriodBreakSections(sectionTimes);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
        border: Border(
          top: BorderSide(color: palette.cardBorder, width: 0.8),
        ),
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
        child: Column(
          children: [
            _DayHeaderRow(
              todayWeekday: todayWeekday,
              semesterStart: semesterStart,
              selectedWeek: widget.selectedWeek,
              isCurrentWeek: isCurrentWeek,
            ),
            Divider(height: 1, thickness: 0.75, color: palette.cardBorder),
            Expanded(
              child: coursesAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('加载失败：$e')),
                data: (allCourses) {
                  final weekCourses = allCourses
                      .where((c) => courseOnWeek(c.weeks, widget.selectedWeek))
                      .toList();

                  if (weekCourses.isEmpty) {
                    return _EmptyWeekHint(
                      hasAnyCourses: allCourses.isNotEmpty,
                      onImport: widget.onImport,
                      onWebViewImport: widget.onWebViewImport,
                    );
                  }

                  final byDay = <int, List<Course>>{
                    for (var d = 1; d <= 7; d++) d: [],
                  };
                  var maxCourseSection = 0;
                  for (final c in weekCourses) {
                    byDay[c.dayOfWeek]?.add(c);
                    if (c.endSection > maxCourseSection) {
                      maxCourseSection = c.endSection;
                    }
                  }

                  final displaySections = math.max(
                    sectionTimes.length,
                    maxCourseSection,
                  );
                  final totalHeight = displaySections * sectionHeight;

                  final currentTimeOffset = isCurrentWeek
                      ? computeCurrentTimeOffset(
                          now: liveNow,
                          sectionTimes: sectionTimes,
                          sectionHeight: sectionHeight,
                          totalSections: displaySections,
                        )
                      : null;

                  final activeSection = isCurrentWeek
                      ? _findActiveSection(
                          liveNow,
                          sectionTimes,
                          displaySections,
                        )
                      : null;

                  return NotificationListener<ScrollStartNotification>(
                    onNotification: (_) {
                      if (_selectedEmptySlot != null) {
                        setState(() => _selectedEmptySlot = null);
                      }
                      return false;
                    },
                    child: SingleChildScrollView(
                      key: const Key('week-view-vertical-scroll'),
                      scrollDirection: Axis.vertical,
                      physics: const AlwaysScrollableScrollPhysics(),
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 84),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _TimeAxis(
                              totalHeight: totalHeight,
                              sectionHeight: sectionHeight,
                              sectionCount: displaySections,
                              sectionTimes: sectionTimes,
                              periodBreaks: periodBreaks,
                              activeSection: activeSection,
                            ),
                            Expanded(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: List.generate(7, (i) {
                                  final day = i + 1;
                                  final isToday =
                                      isCurrentWeek && day == todayWeekday;
                                  final selectedSection =
                                      _selectedEmptySlot?.$1 == day
                                          ? _selectedEmptySlot!.$2
                                          : null;
                                  return Expanded(
                                    child: _DayColumn(
                                      day: day,
                                      sectionHeight: sectionHeight,
                                      sectionCount: displaySections,
                                      isToday: isToday,
                                      courses: byDay[day]!,
                                      totalHeight: totalHeight,
                                      periodBreaks: periodBreaks,
                                      currentTimeOffset:
                                          isToday ? currentTimeOffset : null,
                                      now: liveNow,
                                      sectionTimes: sectionTimes,
                                      selectedEmptySection: selectedSection,
                                      onTapEmptySection: (section) =>
                                          _handleEmptySlotTap(
                                        day,
                                        section,
                                        displaySections,
                                      ),
                                      onLongPressEmptySection: (section) =>
                                          _openQuickAdd(
                                        day,
                                        section,
                                        displaySections,
                                      ),
                                      onTapCourse: (course) {
                                        if (_selectedEmptySlot != null) {
                                          setState(
                                            () => _selectedEmptySlot = null,
                                          );
                                        }
                                        showCourseDetailSheet(
                                          context,
                                          course,
                                          sectionTimes,
                                        );
                                      },
                                      onLongPressCourse: (course) {
                                        if (_selectedEmptySlot != null) {
                                          setState(
                                            () => _selectedEmptySlot = null,
                                          );
                                        }
                                        context.push(
                                          '/course/edit',
                                          extra: course.id,
                                        );
                                      },
                                    ),
                                  );
                                }),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  int? _findActiveSection(
    DateTime now,
    Map<int, SectionTime> sectionTimes,
    int maxSections,
  ) {
    final nowMin = now.hour * 60 + now.minute;
    for (var s = 1; s <= maxSections; s++) {
      final info = sectionTimes[s];
      if (info == null || info.startTime.isEmpty) continue;
      final parts = info.startTime.split(':');
      if (parts.length != 2) continue;
      final h = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      if (h == null || m == null) continue;
      final start = h * 60 + m;
      final end = start + info.durationMinutes;
      if (nowMin >= start && nowMin < end) return s;
    }
    return null;
  }
}

/// 顶部星期表头：左上角显示月份，今天日期用一抹素雅赤陶朱印色标出。
class _DayHeaderRow extends StatelessWidget {
  final int todayWeekday;
  final DateTime? semesterStart;
  final int selectedWeek;
  final bool isCurrentWeek;
  const _DayHeaderRow({
    required this.todayWeekday,
    required this.semesterStart,
    required this.selectedWeek,
    required this.isCurrentWeek,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);
    final dates = semesterStart != null
        ? [
            for (var d = 1; d <= 7; d++)
              dateForWeekday(semesterStart!, selectedWeek, d),
          ]
        : <DateTime>[];
    final hasDates = dates.isNotEmpty;
    final monthLabel = hasDates
        ? (dates.first.month == dates.last.month
            ? '${dates.first.month}月'
            : '${dates.first.month}-${dates.last.month}月')
        : null;

    return Padding(
      padding: const EdgeInsets.only(top: 7, bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: _timeAxisWidth,
            child: monthLabel != null
                ? Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Text(
                          monthLabel,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                            fontSize: 10.5,
                            fontFeatures: kTabularFigures,
                          ),
                        ),
                      ),
                    ),
                  )
                : null,
          ),
          ...List.generate(7, (i) {
            final day = i + 1;
            final isToday = isCurrentWeek && day == todayWeekday;
            final isWeekend = day >= 6;
            final date = hasDates ? dates[i] : null;
            final mutedColor = isWeekend
                ? theme.colorScheme.onSurfaceVariant.withAlpha(170)
                : theme.colorScheme.onSurfaceVariant;

            return Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '周${WeekView._dayLabels[i]}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontSize: 11.5,
                        height: 1.1,
                        fontWeight: isToday ? FontWeight.w600 : FontWeight.w500,
                        color: isToday ? palette.liveAccent : mutedColor,
                      ),
                    ),
                    if (date != null) ...[
                      const SizedBox(height: 3),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: isToday
                            ? BoxDecoration(
                                color: palette.liveAccent,
                                borderRadius: BorderRadius.circular(999),
                              )
                            : null,
                        child: Text(
                          '${date.day}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 10.5,
                            height: 1.05,
                            fontWeight:
                                isToday ? FontWeight.w600 : FontWeight.w500,
                            fontFeatures: kTabularFigures,
                            color: isToday
                                ? theme.colorScheme.onTertiary
                                : mutedColor.withAlpha(205),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

/// 左侧节次 + 起止时间（上下排列，等宽数字）。
class _TimeAxis extends StatelessWidget {
  final double totalHeight;
  final double sectionHeight;
  final int sectionCount;
  final Map<int, SectionTime> sectionTimes;
  final Set<int> periodBreaks;
  final int? activeSection;

  const _TimeAxis({
    required this.totalHeight,
    required this.sectionHeight,
    required this.sectionCount,
    required this.sectionTimes,
    required this.periodBreaks,
    required this.activeSection,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);
    return SizedBox(
      key: const Key('week-view-time-axis'),
      width: _timeAxisWidth,
      height: totalHeight,
      child: Stack(
        children: List.generate(sectionCount, (i) {
          final section = i + 1;
          final sectionTime = sectionTimes[section];
          final startTime = sectionTime?.startTime ?? '';
          final endTime = sectionTime?.endTime ?? '';
          final isBreakAfter = periodBreaks.contains(section);
          final isActive = activeSection == section;
          final numberColor = isActive
              ? palette.liveAccent
              : theme.colorScheme.onSurface.withAlpha(185);
          final clockColor = isActive
              ? palette.liveAccent.withAlpha(205)
              : theme.colorScheme.onSurfaceVariant.withAlpha(170);

          return Positioned(
            top: i * sectionHeight,
            left: 0,
            right: 0,
            height: sectionHeight,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: isBreakAfter
                        ? palette.periodDivider
                        : palette.gridLine.withAlpha(140),
                    width: isBreakAfter ? 1.1 : 0.5,
                  ),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.only(right: 5, left: 2),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '$section',
                          key: ValueKey('section-axis-$section'),
                          semanticsLabel: '第$section节',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: numberColor,
                            fontSize: 10.5,
                            height: 1.05,
                            fontWeight: FontWeight.w700,
                            fontFeatures: kTabularFigures,
                          ),
                        ),
                        if (startTime.isNotEmpty) const SizedBox(height: 2.5),
                        if (startTime.isNotEmpty)
                          Text(
                            startTime,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: clockColor,
                              fontSize: 8.5,
                              height: 1.05,
                              fontFeatures: kTabularFigures,
                            ),
                          ),
                        if (endTime.isNotEmpty) const SizedBox(height: 1),
                        if (endTime.isNotEmpty)
                          Text(
                            endTime,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: clockColor.withAlpha(165),
                              fontSize: 8.0,
                              height: 1.05,
                              fontFeatures: kTabularFigures,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

/// 单日列：素纸方格底网 + 冲突并排课程块 + 空白格快捷加课 + 当日实时细线。
class _DayColumn extends StatelessWidget {
  final int day;
  final bool isToday;
  final List<Course> courses;
  final double sectionHeight;
  final int sectionCount;
  final double totalHeight;
  final Set<int> periodBreaks;
  final double? currentTimeOffset;
  final DateTime now;
  final Map<int, SectionTime> sectionTimes;
  final int? selectedEmptySection;
  final ValueChanged<int> onTapEmptySection;
  final ValueChanged<int> onLongPressEmptySection;
  final void Function(Course) onTapCourse;
  final void Function(Course) onLongPressCourse;

  const _DayColumn({
    required this.day,
    required this.isToday,
    required this.courses,
    required this.sectionHeight,
    required this.sectionCount,
    required this.totalHeight,
    required this.periodBreaks,
    required this.currentTimeOffset,
    required this.now,
    required this.sectionTimes,
    required this.selectedEmptySection,
    required this.onTapEmptySection,
    required this.onLongPressEmptySection,
    required this.onTapCourse,
    required this.onLongPressCourse,
  });

  int _sectionForDy(double dy) => (dy ~/ sectionHeight + 1).clamp(1, sectionCount);

  @override
  Widget build(BuildContext context) {
    final palette = HormonePalette.of(context);
    final placements = layoutDayCourses(courses);

    return Container(
      height: totalHeight,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: isToday ? palette.todayColumnWash : Colors.transparent,
        border: Border(
          left: BorderSide(color: palette.gridLine, width: 0.6),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final colWidth = constraints.maxWidth;

          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (details) =>
                      onTapEmptySection(_sectionForDy(details.localPosition.dy)),
                  onLongPressStart: (details) => onLongPressEmptySection(
                    _sectionForDy(details.localPosition.dy),
                  ),
                  child: Column(
                    children: List.generate(sectionCount, (i) {
                      final section = i + 1;
                      final isBreakAfter = periodBreaks.contains(section);
                      return SizedBox(
                        height: sectionHeight,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: isBreakAfter
                                    ? palette.periodDivider
                                    : palette.gridLine,
                                width: isBreakAfter ? 1.1 : 0.55,
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
              ),
              if (selectedEmptySection != null)
                Positioned(
                  key: ValueKey('empty-slot-ghost-$day-$selectedEmptySection'),
                  top: (selectedEmptySection! - 1) * sectionHeight + _cardInset,
                  left: _cardInset,
                  right: _cardInset,
                  height: sectionHeight - _cardInset * 2,
                  child: _EmptySlotGhostCard(
                    onTap: () => onTapEmptySection(selectedEmptySection!),
                  ),
                ),
              ...placements.map((placement) {
                final c = placement.course;
                final safeStart = c.startSection.clamp(1, sectionCount);
                final safeEnd = c.endSection.clamp(safeStart, sectionCount);
                final top = (safeStart - 1) * sectionHeight + _cardInset;
                final height = math.max(
                  18.0,
                  (safeEnd - safeStart + 1) * sectionHeight - _cardInset * 2,
                );
                final totalGap = _cardInset * 2 +
                    (placement.columnCount - 1) * _conflictGap;
                final cardWidth = math.max(
                  16.0,
                  (colWidth - totalGap) / placement.columnCount,
                );
                final left = _cardInset +
                    placement.columnIndex * (cardWidth + _conflictGap);
                final ongoing = isToday &&
                    isCourseOngoingNow(
                      course: c,
                      now: now,
                      sectionTimes: sectionTimes,
                    );

                return Positioned(
                  key: ValueKey('slot-${c.id}'),
                  top: top,
                  left: left,
                  width: cardWidth,
                  height: height,
                  child: CourseCard(
                    key: ValueKey(c.id),
                    course: c,
                    isOngoing: ongoing,
                    onTap: () => onTapCourse(c),
                    onLongPress: () => onLongPressCourse(c),
                  ),
                );
              }),
              if (currentTimeOffset != null)
                Positioned(
                  key: const Key('week-view-current-time-line'),
                  top: (currentTimeOffset! - 3).clamp(0.0, totalHeight - 6),
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: _CurrentTimeBeam(color: palette.liveAccent),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// 空白格轻点后出现的素雅 `+` 占位块，再点一次即直达预填该星期节次的编辑页。
class _EmptySlotGhostCard extends StatelessWidget {
  final VoidCallback onTap;
  const _EmptySlotGhostCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);
    return StaggeredEntrance(
      index: 0,
      duration: const Duration(milliseconds: 160),
      offsetY: 0,
      beginScale: 0.94,
      child: TactileBounce(
        child: Material(
          color: palette.surfaceSubtle,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6.5),
            side: BorderSide(color: theme.colorScheme.primary, width: 1.1),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Center(
              child: Icon(
                Icons.add_rounded,
                size: 18,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 今日列的极细赤陶色实时时间线（无光晕、干净克制）。
class _CurrentTimeBeam extends StatelessWidget {
  final Color color;
  const _CurrentTimeBeam({required this.color});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 6,
      child: Row(
        children: [
          Container(
            width: 5.5,
            height: 5.5,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          Expanded(
            child: Container(
              height: 1.25,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// 课程卡片：扁平哑光手账淡彩 + 同色系深墨文字 + 精准窄圆角 + 实色细轨。
///
/// 彻底移除渐变、白边高光与彩色阴影，无论旧色还是新莫兰迪色都在渲染层
/// 自动调和融入当前素纸/墨石主题；教室固定底部保留多行空间。
class CourseCard extends StatelessWidget {
  final Course course;
  final bool isOngoing;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const CourseCard({
    super.key,
    required this.course,
    this.isOngoing = false,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = harmonizeCourseAccent(
      Color(course.colorValue),
      theme.brightness,
    );
    final surface = courseCardSurfaceColor(
      accent,
      theme.colorScheme,
      theme.brightness,
    );
    final foreground = courseCardTintedInk(accent, surface, theme.brightness);
    final border = isOngoing
        ? palette.liveAccent
        : Color.alphaBlend(
            accent.withAlpha(isDark ? 92 : 68),
            surface,
          );

    return Semantics(
      container: true,
      button: true,
      excludeSemantics: true,
      label: _semanticLabel,
      hint: '点击查看详情，长按编辑',
      child: TactileBounce(
        pressedScale: 0.975,
        child: Material(
          color: surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6.5),
            side: BorderSide(
              color: border,
              width: isOngoing ? 1.25 : 0.7,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              AppHaptics.cardPress();
              onTap();
            },
            onLongPress: () {
              AppHaptics.longPress();
              onLongPress();
            },
            overlayColor: WidgetStatePropertyAll(accent.withAlpha(24)),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compactWidth = constraints.maxWidth < 56;
                final compactHeight = constraints.maxHeight < 64;
                final hasLocation =
                    course.location?.trim().isNotEmpty ?? false;
                final hasTeacher = course.teacher?.trim().isNotEmpty ?? false;
                final showLocation = constraints.maxHeight >= 40 && hasLocation;
                final showTeacher = hasTeacher &&
                    (constraints.maxHeight >= 132 ||
                        (!showLocation && constraints.maxHeight >= 72));
                final fontSize = compactWidth ? 10.5 : 11.5;
                final locationLines = compactHeight ? 2 : 3;
                final locationFontSize = compactWidth ? 8.5 : 9.0;
                final locationHeight = showLocation
                    ? locationLines * locationFontSize * 1.05 + 2
                    : 0.0;
                final teacherHeight = showTeacher
                    ? (compactWidth ? 8.5 : 9.0) * 1.15 + 2
                    : 0.0;
                final detailHeight = locationHeight + teacherHeight;
                final verticalPadding = constraints.maxHeight < 56 ? 2.5 : 5.0;
                final titleHeight = constraints.maxHeight -
                    verticalPadding * 2 -
                    detailHeight;
                final titleLines =
                    (titleHeight / (fontSize * 1.08)).floor().clamp(1, 4);

                return Stack(
                  children: [
                    Positioned(
                      key: const Key('course-card-color-rail'),
                      left: 0,
                      top: 0,
                      bottom: 0,
                      width: compactWidth ? 2.8 : 3.2,
                      child: ColoredBox(color: accent),
                    ),
                    if (isOngoing)
                      Positioned(
                        top: 4,
                        right: 4,
                        child: Container(
                          width: 4.5,
                          height: 4.5,
                          decoration: BoxDecoration(
                            color: palette.liveAccent,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    Positioned.fill(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          compactWidth ? 6 : 7.5,
                          verticalPadding,
                          compactWidth ? 3 : 5,
                          verticalPadding,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Align(
                                alignment: Alignment.topLeft,
                                child: Text(
                                  course.name,
                                  key: const Key('course-card-name'),
                                  maxLines: titleLines,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: fontSize,
                                    height: 1.08,
                                    letterSpacing:
                                        compactWidth ? -0.35 : -0.15,
                                    fontWeight: FontWeight.w700,
                                    color: foreground,
                                  ),
                                ),
                              ),
                            ),
                            if (showTeacher)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 2),
                                child: _CourseCardMeta(
                                  key: const Key('course-card-teacher'),
                                  value: course.teacher!.trim(),
                                  color: foreground.withAlpha(190),
                                  fontSize: compactWidth ? 8.5 : 9,
                                ),
                              ),
                            if (showLocation)
                              _CourseCardLocation(
                                value: course.location!.trim(),
                                color: foreground.withAlpha(225),
                                dividerColor: accent.withAlpha(
                                  isDark ? 68 : 48,
                                ),
                                fontSize: locationFontSize,
                                maxLines: locationLines,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  String get _semanticLabel {
    final details = <String>[
      course.name,
      '周${WeekView._dayLabels[course.dayOfWeek - 1]}',
      '第${course.startSection}到${course.endSection}节',
      if (course.location != null && course.location!.trim().isNotEmpty)
        course.location!.trim(),
      if (course.teacher != null && course.teacher!.trim().isNotEmpty)
        course.teacher!.trim(),
    ];
    return details.join('，');
  }
}

/// 固定在课程卡片底部的教室区；极细分隔线帮助快速扫视。
class _CourseCardLocation extends StatelessWidget {
  final String value;
  final Color color;
  final Color dividerColor;
  final double fontSize;
  final int maxLines;

  const _CourseCardLocation({
    required this.value,
    required this.color,
    required this.dividerColor,
    required this.fontSize,
    required this.maxLines,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: maxLines * fontSize * 1.05 + 2,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: dividerColor, width: 0.5),
          ),
        ),
        child: Align(
          alignment: Alignment.bottomLeft,
          child: Text(
            value,
            key: const Key('course-card-location'),
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
            softWrap: true,
            style: TextStyle(
              fontSize: fontSize,
              height: 1.05,
              letterSpacing: -0.2,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ),
    );
  }
}

class _CourseCardMeta extends StatelessWidget {
  final String value;
  final Color color;
  final double fontSize;

  const _CourseCardMeta({
    super.key,
    required this.value,
    required this.color,
    required this.fontSize,
  });

  @override
  Widget build(BuildContext context) {
    return Text(
      value,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: fontSize,
        height: 1.15,
        fontWeight: FontWeight.w600,
        color: color,
      ),
    );
  }
}

/// 将课程色轻柔混入纸面，保持低饱和淡彩手账质感。
Color courseCardSurfaceColor(
  Color accent,
  ColorScheme colorScheme,
  Brightness brightness,
) {
  final alpha = brightness == Brightness.dark ? 54 : 36;
  return Color.alphaBlend(accent.withAlpha(alpha), colorScheme.surface);
}

/// 生成与课程色同色相的深墨/暖白前景色，既与淡彩卡面浑然一体又确保高对比度。
Color courseCardTintedInk(
  Color accent,
  Color surface,
  Brightness brightness,
) {
  final hsl = HSLColor.fromColor(accent);
  final candidate = brightness == Brightness.dark
      ? hsl
          .withSaturation((hsl.saturation * 0.42).clamp(0.06, 0.24))
          .withLightness(0.92)
          .toColor()
      : hsl
          .withSaturation((hsl.saturation * 0.55).clamp(0.10, 0.34))
          .withLightness(0.18)
          .toColor();
  if (_contrastRatio(candidate, surface) >= 5.5) {
    return candidate;
  }
  return courseCardForegroundColor(surface);
}

/// 在深色墨水和白色之间选择对比度更高的课程卡片前景色。
Color courseCardForegroundColor(Color background) {
  const darkInk = Color(0xFF1A1917);
  const lightInk = Colors.white;
  return _contrastRatio(darkInk, background) >=
          _contrastRatio(lightInk, background)
      ? darkInk
      : lightInk;
}

double _contrastRatio(Color foreground, Color background) {
  final fg = foreground.computeLuminance();
  final bg = background.computeLuminance();
  final lighter = fg > bg ? fg : bg;
  final darker = fg > bg ? bg : fg;
  return (lighter + 0.05) / (darker + 0.05);
}

/// 无课程时的素雅空状态。区分"无任何课程"和"本周无课"。
class _EmptyWeekHint extends StatelessWidget {
  final bool hasAnyCourses;
  final VoidCallback? onImport;
  final VoidCallback? onWebViewImport;
  const _EmptyWeekHint({
    required this.hasAnyCourses,
    this.onImport,
    this.onWebViewImport,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: palette.surfaceSubtle,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: palette.cardBorder),
              ),
              child: Icon(
                hasAnyCourses
                    ? Icons.wb_sunny_outlined
                    : Icons.calendar_today_outlined,
                size: 24,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              hasAnyCourses ? '本周暂无课程' : '尚未导入课程',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              hasAnyCourses
                  ? '当前周次没有安排，左右滑动查看其他周次'
                  : '从教务系统导入、导入课表文件或手动添加',
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            if (!hasAnyCourses &&
                (onImport != null || onWebViewImport != null)) ...[
              const SizedBox(height: 20),
              if (onWebViewImport != null)
                TactileBounce(
                  child: SizedBox(
                    width: 212,
                    child: FilledButton.icon(
                      onPressed: () {
                        AppHaptics.cardPress();
                        onWebViewImport!();
                      },
                      icon: const Icon(Icons.school_outlined, size: 18),
                      label: const Text('从教务导入'),
                    ),
                  ),
                ),
              if (onWebViewImport != null && onImport != null)
                const SizedBox(height: 10),
              if (onImport != null)
                TactileBounce(
                  child: SizedBox(
                    width: 212,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        AppHaptics.tap();
                        onImport!();
                      },
                      icon: const Icon(Icons.upload_file_outlined, size: 18),
                      label: const Text('导入课表'),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
