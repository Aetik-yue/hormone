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
const double _cardInset = 3.5;

/// 冲突并排卡片之间的横向间距。
const double _conflictGap = 2.0;

/// 左侧时间轴宽度（与无障碍及滚动测试契约保持一致）。
const double _timeAxisWidth = 40.0;

/// 周视图课程表：固定星期表头 + 左侧节次时间轴 + 7 天模块化课表网格。
///
/// 支持冲突课程并排排布、上午/下午/晚间时段节律分界线、当日实时时间线、
/// 卡片对角波浪入场与弹性按压，以及空白格「轻点预览 `+`、再点或长按直达预填加课」。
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
    // 只取一次当前日期，避免多次 DateTime.now() 在午夜边界不一致。
    final todayDate = ref.watch(scheduleDateProvider);
    final liveNow = DateTime(
      todayDate.year,
      todayDate.month,
      todayDate.day,
      _clockNow.hour,
      _clockNow.minute,
    );
    final todayWeekday = todayDate.weekday; // 1..7

    // 节高随系统字号缩放（clamp 1.0–1.6）：大字号下自动加高避免挤压。
    final sectionHeight = _sectionHeight *
        (MediaQuery.textScalerOf(context).scale(12) / 12).clamp(1.0, 1.6);

    // 学期开学日期，用于推算选中周每天的实际日期。
    final semester = ref.watch(activeSemesterProvider).valueOrNull;
    final semesterStart = semester?.scheduleStart(todayDate);
    // 仅当查看的是当前周时，才高亮"今天"所在列（避免查看历史/未来周时
    // 误高亮某一天的日期）。currentWeek>0 防御开学前误判。
    final currentWeek = semesterStart != null
        ? computeCurrentWeek(semesterStart, todayDate)
        : 0;
    final isCurrentWeek =
        currentWeek > 0 && currentWeek == widget.selectedWeek;

    final periodBreaks = findPeriodBreakSections(sectionTimes);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        border: Border(
          top: BorderSide(color: palette.cardBorder, width: 1),
        ),
        boxShadow: [
          BoxShadow(
            color: theme.colorScheme.primary.withAlpha(
              theme.brightness == Brightness.dark ? 18 : 12,
            ),
            blurRadius: 18,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        child: Column(
          children: [
            _DayHeaderRow(
              todayWeekday: todayWeekday,
              semesterStart: semesterStart,
              selectedWeek: widget.selectedWeek,
              isCurrentWeek: isCurrentWeek,
            ),
            Divider(height: 1, thickness: 0.8, color: palette.cardBorder),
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

/// 顶部星期表头：左上角显示月份，每列星期下方显示日期；今天以渐变珊瑚胶囊高亮。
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
                            fontWeight: FontWeight.w700,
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
                ? theme.colorScheme.onSurfaceVariant.withAlpha(175)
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
                        fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                        color: isToday ? palette.liveAccent : mutedColor,
                      ),
                    ),
                    if (date != null) ...[
                      const SizedBox(height: 3),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6.5,
                          vertical: 1.5,
                        ),
                        decoration: isToday
                            ? BoxDecoration(
                                gradient: harmonizedAccentGradient(
                                  palette.liveAccent,
                                  brightness: theme.brightness,
                                  hueShift: -12,
                                ),
                                borderRadius: BorderRadius.circular(999),
                                boxShadow: [
                                  BoxShadow(
                                    color: palette.liveAccent.withAlpha(90),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              )
                            : null,
                        child: Text(
                          '${date.day}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 10.5,
                            height: 1.05,
                            fontWeight:
                                isToday ? FontWeight.w700 : FontWeight.w600,
                            fontFeatures: kTabularFigures,
                            color: isToday
                                ? theme.colorScheme.onTertiary
                                : mutedColor.withAlpha(210),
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

/// 左侧节次 + 该节起止时间（上下排列，使用自定义时间表与等宽数字）。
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
              : theme.colorScheme.onSurface.withAlpha(190);
          final clockColor = isActive
              ? palette.liveAccent.withAlpha(210)
              : theme.colorScheme.onSurfaceVariant.withAlpha(175);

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
                        : palette.gridLine.withAlpha(130),
                    width: isBreakAfter ? 1.2 : 0.5,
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
                        Container(
                          padding: isActive
                              ? const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 1,
                                )
                              : EdgeInsets.zero,
                          decoration: isActive
                              ? BoxDecoration(
                                  color: palette.liveAccentSoft,
                                  borderRadius: BorderRadius.circular(5),
                                )
                              : null,
                          child: Text(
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

/// 单日列：按节次定位课程卡片，支持冲突并排、时段节律线、空白格快捷加课与今日实时线。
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
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);
    final placements = layoutDayCourses(courses);

    return Container(
      height: totalHeight,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: isToday
            ? LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  palette.todayColumnWash,
                  palette.todayColumnWash.withAlpha(
                    theme.brightness == Brightness.dark ? 10 : 6,
                  ),
                ],
              )
            : null,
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
              // 课表网格背景：同时承接空白格点按/长按快捷加课，位于课程卡片下方不干扰卡片交互。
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
                                width: isBreakAfter ? 1.2 : 0.6,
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
                  child: StaggeredEntrance(
                    index: (day - 1) + ((safeStart - 1) ~/ 2),
                    stepDelay: const Duration(milliseconds: 20),
                    duration: const Duration(milliseconds: 280),
                    offsetY: 8,
                    beginScale: 0.93,
                    curve: Curves.easeOutBack,
                    child: CourseCard(
                      key: ValueKey(c.id),
                      course: c,
                      isOngoing: ongoing,
                      onTap: () => onTapCourse(c),
                      onLongPress: () => onLongPressCourse(c),
                    ),
                  ),
                );
              }),
              if (currentTimeOffset != null)
                Positioned(
                  key: const Key('week-view-current-time-line'),
                  top: (currentTimeOffset! - 4).clamp(0.0, totalHeight - 8),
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

/// 点选空白节次后弹出的渐变 `+` 幽灵格，再点一次即直达预填该星期与节次的编辑页。
class _EmptySlotGhostCard extends StatelessWidget {
  final VoidCallback onTap;
  const _EmptySlotGhostCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return StaggeredEntrance(
      index: 0,
      duration: const Duration(milliseconds: 220),
      offsetY: 0,
      beginScale: 0.82,
      curve: Curves.easeOutBack,
      child: TactileBounce(
        pressedScale: 0.92,
        child: Material(
          color: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: colors.primary, width: 1.4),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Ink(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    colors.primaryContainer.withAlpha(210),
                    colors.primary.withAlpha(46),
                  ],
                ),
              ),
              child: Center(
                child: Icon(
                  Icons.add_rounded,
                  size: 20,
                  color: colors.primary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 今日列的「此时此刻」珊瑚红流光时间线。
class _CurrentTimeBeam extends StatelessWidget {
  final Color color;
  const _CurrentTimeBeam({required this.color});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 8,
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: color.withAlpha(140),
                  blurRadius: 6,
                  spreadRadius: 1.5,
                ),
              ],
            ),
          ),
          Expanded(
            child: Container(
              height: 1.8,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    color,
                    color.withAlpha(200),
                    color.withAlpha(110),
                  ],
                ),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 课程卡片：渐变色轨 + 三段对角柔光卡面 + 果冻弹性按压 + 触感反馈。
///
/// 教室固定在卡片底部并保留多行空间；教师仅在高卡片中补充展示。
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
    final accent = Color(course.colorValue);
    final surface = courseCardSurfaceColor(
      accent,
      theme.colorScheme,
      theme.brightness,
    );
    final surfaceTop = Color.alphaBlend(
      (isDark ? Colors.white : Colors.white).withAlpha(isDark ? 12 : 70),
      surface,
    );
    final surfaceBottom = Color.alphaBlend(
      accent.withAlpha(isDark ? 105 : 74),
      theme.colorScheme.surface,
    );
    final foreground = courseCardForegroundColor(surface);
    final border = isOngoing
        ? palette.liveAccent
        : Color.alphaBlend(
            accent.withAlpha(isDark ? 132 : 98),
            surface,
          );

    return Semantics(
      container: true,
      button: true,
      excludeSemantics: true,
      label: _semanticLabel,
      hint: '点击查看详情，长按编辑',
      child: TactileBounce(
        pressedScale: 0.945,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9.5),
            boxShadow: isOngoing
                ? [
                    BoxShadow(
                      color: palette.liveAccent.withAlpha(isDark ? 85 : 55),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : [
                    BoxShadow(
                      color: accent.withAlpha(isDark ? 28 : 22),
                      blurRadius: 4,
                      offset: const Offset(0, 1.5),
                    ),
                  ],
          ),
          child: Material(
            color: surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(9.5),
              side: BorderSide(
                color: border,
                width: isOngoing ? 1.45 : 0.8,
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
              splashColor: accent.withAlpha(46),
              highlightColor: accent.withAlpha(22),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    stops: const [0.0, 0.45, 1.0],
                    colors: [surfaceTop, surface, surfaceBottom],
                  ),
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final compactWidth = constraints.maxWidth < 56;
                    final compactHeight = constraints.maxHeight < 64;
                    final hasLocation =
                        course.location?.trim().isNotEmpty ?? false;
                    final hasTeacher =
                        course.teacher?.trim().isNotEmpty ?? false;
                    final showLocation =
                        constraints.maxHeight >= 40 && hasLocation;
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
                    final verticalPadding =
                        constraints.maxHeight < 56 ? 2.5 : 5.0;
                    final titleHeight = constraints.maxHeight -
                        verticalPadding * 2 -
                        detailHeight;
                    final titleLines =
                        (titleHeight / (fontSize * 1.08)).floor().clamp(1, 4);

                    return Stack(
                      children: [
                        // 顶部微高光镜面细线，赋予卡片温润亚克力质感。
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          height: 1,
                          child: ColoredBox(
                            color: Colors.white.withAlpha(isDark ? 24 : 130),
                          ),
                        ),
                        Positioned(
                          key: const Key('course-card-color-rail'),
                          left: 0,
                          top: 0,
                          bottom: 0,
                          width: compactWidth ? 3 : 4,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: harmonizedAccentGradient(
                                accent,
                                brightness: theme.brightness,
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                hueShift: 18,
                              ),
                            ),
                          ),
                        ),
                        if (isOngoing)
                          Positioned(
                            top: 4,
                            right: 4,
                            child: Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: palette.liveAccent,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: palette.liveAccent.withAlpha(150),
                                    blurRadius: 4,
                                    spreadRadius: 1,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        Positioned.fill(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              compactWidth ? 6 : 8,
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
                                      color: foreground.withAlpha(210),
                                      fontSize: compactWidth ? 8.5 : 9,
                                    ),
                                  ),
                                if (showLocation)
                                  _CourseCardLocation(
                                    value: course.location!.trim(),
                                    color: foreground,
                                    dividerColor: accent.withAlpha(
                                      isDark ? 95 : 75,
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

/// 固定在课程卡片底部的教室区；细分隔线让扫视时能快速定位关键信息。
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
            top: BorderSide(color: dividerColor, width: 0.6),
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

/// 将课程色混入主题表面，降低一屏七列课程块的色彩噪声。
Color courseCardSurfaceColor(
  Color accent,
  ColorScheme colorScheme,
  Brightness brightness,
) {
  final alpha = brightness == Brightness.dark ? 66 : 42;
  return Color.alphaBlend(accent.withAlpha(alpha), colorScheme.surface);
}

/// 在深色墨水和白色之间选择对比度更高的课程卡片前景色。
Color courseCardForegroundColor(Color background) {
  const darkInk = Color(0xFF101522);
  const lightInk = Colors.white;
  final backgroundLuminance = background.computeLuminance();

  double contrast(Color foreground) {
    final foregroundLuminance = foreground.computeLuminance();
    final lighter = foregroundLuminance > backgroundLuminance
        ? foregroundLuminance
        : backgroundLuminance;
    final darker = foregroundLuminance > backgroundLuminance
        ? backgroundLuminance
        : foregroundLuminance;
    return (lighter + 0.05) / (darker + 0.05);
  }

  return contrast(darkInk) >= contrast(lightInk) ? darkInk : lightInk;
}

/// 无课程时的友好空状态。区分"无任何课程"和"本周无课"。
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
    final colors = theme.colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: StaggeredEntrance(
          duration: const Duration(milliseconds: 340),
          offsetY: 16,
          beginScale: 0.94,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  gradient: harmonizedAccentGradient(
                    colors.primary,
                    brightness: theme.brightness,
                    hueShift: 24,
                  ),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: colors.primary.withAlpha(
                        theme.brightness == Brightness.dark ? 85 : 65,
                      ),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Icon(
                  hasAnyCourses
                      ? Icons.wb_sunny_outlined
                      : Icons.calendar_today_outlined,
                  size: 34,
                  color: colors.onPrimary,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                hasAnyCourses ? '本周暂无课程' : '尚未导入课程',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                hasAnyCourses
                    ? '当前周次没有安排课程，左右滑动查看其他周次'
                    : '从学校教务系统一键抓取，或导入课表文件与手动添加',
                style: theme.textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
              if (!hasAnyCourses &&
                  (onImport != null || onWebViewImport != null)) ...[
                const SizedBox(height: 22),
                if (onWebViewImport != null)
                  TactileBounce(
                    child: SizedBox(
                      width: 224,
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
                      width: 224,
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
      ),
    );
  }
}
