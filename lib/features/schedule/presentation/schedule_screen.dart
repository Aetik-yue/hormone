import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:hormone/core/models/course.dart';
import 'package:hormone/core/motion/app_motion.dart';
import 'package:hormone/core/theme/app_theme.dart';
import 'package:hormone/data/providers/database_providers.dart';
import 'package:hormone/features/schedule/domain/schedule_helpers.dart';
import 'package:hormone/features/settings/application/section_times_provider.dart';
import '../application/schedule_providers.dart';
import '../../semester/application/semester_providers.dart';
import 'course_detail_sheet.dart';
import 'course_search_delegate.dart';
import 'week_view.dart';

/// 课程表主页：极简无框顶栏 + 克制周次切换条 + 细线进度 + 素纸周视图。
class ScheduleScreen extends ConsumerStatefulWidget {
  const ScheduleScreen({super.key});

  @override
  ConsumerState<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends ConsumerState<ScheduleScreen> {
  late PageController _pageController;
  late int _lastSyncedWeek;
  int _weekDirection = 1;
  bool _updatingFromPageView = false;
  int? _animatingTargetPage;

  @override
  void initState() {
    super.initState();
    final initialWeek = ref.read(selectedWeekProvider);
    _lastSyncedWeek = initialWeek;
    _pageController = PageController(initialPage: initialWeek - 1);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selectedWeek = ref.watch(selectedWeekProvider);
    final activeSemester = ref.watch(activeSemesterProvider);

    final semesterName =
        activeSemester.whenOrNull(data: (s) => s?.name) ?? '未设置学期';
    final totalWeeks =
        activeSemester.whenOrNull(data: (s) => s?.totalWeeks) ?? 18;

    final today = ref.watch(scheduleDateProvider);
    final computedWeek = activeSemester.valueOrNull?.weekOn(today);
    final hasCurrentWeek =
        computedWeek != null && computedWeek >= 1 && computedWeek <= totalWeeks;
    final isCurrentWeek = hasCurrentWeek && computedWeek == selectedWeek;
    final termStatusLabel = computedWeek == null
        ? null
        : computedWeek < 1
            ? '未开学'
            : computedWeek > totalWeeks
                ? '已结束'
                : null;

    ref.listen<int>(selectedWeekProvider, (prev, next) {
      if (prev != null && prev != next) {
        _weekDirection = next > prev ? 1 : -1;
      }
      if (_updatingFromPageView) return;
      _lastSyncedWeek = next;
      _schedulePageSync(next, totalWeeks);
    });
    if (!_updatingFromPageView &&
        _animatingTargetPage == null &&
        selectedWeek != _lastSyncedWeek) {
      _weekDirection = selectedWeek > _lastSyncedWeek ? 1 : -1;
      _lastSyncedWeek = selectedWeek;
      _schedulePageSync(selectedWeek, totalWeeks);
    }

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 52,
        titleSpacing: 16,
        title: InkWell(
          onTap: () {
            AppHaptics.tap();
            _showSemesterPicker(context, ref);
          },
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    semesterName.isEmpty ? '未命名学期' : semesterName,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
        centerTitle: false,
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            tooltip: '搜索课程',
            onPressed: () {
              AppHaptics.tap();
              _openCourseSearch(context, ref);
            },
          ),
          PopupMenuButton<_ScheduleMenuAction>(
            icon: const Icon(Icons.more_vert),
            tooltip: '更多',
            onOpened: AppHaptics.tap,
            onSelected: (action) {
              AppHaptics.tap();
              switch (action) {
                case _ScheduleMenuAction.today:
                  _showTodaySheet(context, ref);
                case _ScheduleMenuAction.importGuide:
                  context.push('/import/guide');
                case _ScheduleMenuAction.settings:
                  context.push('/settings');
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: _ScheduleMenuAction.today,
                child: _ScheduleMenuItem(
                  icon: Icons.today_outlined,
                  label: '今日课程',
                ),
              ),
              PopupMenuItem(
                value: _ScheduleMenuAction.importGuide,
                child: _ScheduleMenuItem(
                  icon: Icons.help_outline_rounded,
                  label: '课程抓取说明',
                ),
              ),
              PopupMenuItem(
                value: _ScheduleMenuAction.settings,
                child: _ScheduleMenuItem(
                  icon: Icons.settings_outlined,
                  label: '设置',
                ),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          _WeekSelector(
            selectedWeek: selectedWeek,
            totalWeeks: totalWeeks,
            weekDirection: _weekDirection,
            hasCurrentWeek: hasCurrentWeek,
            isCurrentWeek: isCurrentWeek,
            currentWeek: hasCurrentWeek ? computedWeek : null,
            termStatusLabel: termStatusLabel,
            onPrev: () {
              AppHaptics.tap();
              _animateToWeek(selectedWeek - 1, totalWeeks);
            },
            onNext: () {
              AppHaptics.tap();
              _animateToWeek(selectedWeek + 1, totalWeeks);
            },
            onJumpToWeek: (week) {
              AppHaptics.cardPress();
              _animateToWeek(week, totalWeeks);
            },
          ),
          _WeekProgressIndicator(
            controller: _pageController,
            selectedWeek: selectedWeek,
            totalWeeks: totalWeeks,
            currentWeek: hasCurrentWeek ? computedWeek : null,
          ),
          Expanded(
            child: PageView.builder(
              controller: _pageController,
              itemCount: totalWeeks,
              allowImplicitScrolling: true,
              physics: const _SchedulePagePhysics(
                parent: BouncingScrollPhysics(),
              ),
              onPageChanged: (index) {
                final week = index + 1;
                if (_animatingTargetPage == index) {
                  _animatingTargetPage = null;
                }
                final current = ref.read(selectedWeekProvider);
                if (week != current) {
                  AppHaptics.pageSnap();
                  _weekDirection = week > current ? 1 : -1;
                  _updatingFromPageView = true;
                  _lastSyncedWeek = week;
                  ref
                      .read(selectedWeekProvider.notifier)
                      .goTo(week, totalWeeks: totalWeeks);
                  _updatingFromPageView = false;
                }
              },
              itemBuilder: (context, index) {
                final week = index + 1;
                final page = RepaintBoundary(
                  child: WeekView(
                    key: ValueKey(week),
                    selectedWeek: week,
                    onImport: () => context.push('/import'),
                    onWebViewImport: () => context.push('/import/webview'),
                  ),
                );
                return AnimatedBuilder(
                  animation: _pageController,
                  child: page,
                  builder: (context, child) {
                    var currentPage = index.toDouble();
                    if (_pageController.hasClients &&
                        _pageController.position.hasContentDimensions) {
                      currentPage = _pageController.page ?? currentPage;
                    }
                    final distance =
                        (currentPage - index).abs().clamp(0.0, 1.0).toDouble();
                    if (distance < 0.001) return child!;
                    return Opacity(
                      opacity: 1 - distance * 0.08,
                      child: child,
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: _MinimalActionFab(
        onPressed: () {
          AppHaptics.cardPress();
          context.push('/course/edit');
        },
        onLongPress: () {
          AppHaptics.longPress();
          _showQuickActionsSheet(context, ref);
        },
      ),
    );
  }

  /// 长按右下角按钮呼出素雅快捷操作列表。
  void _showQuickActionsSheet(BuildContext context, WidgetRef ref) {
    final hostContext = context;
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        return SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 2, 20, 10),
                child: Text('快捷操作', style: theme.textTheme.titleMedium),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.add_rounded),
                title: const Text('手动添加课程'),
                onTap: () {
                  AppHaptics.tap();
                  Navigator.of(ctx).pop();
                  if (hostContext.mounted) hostContext.push('/course/edit');
                },
              ),
              ListTile(
                leading: const Icon(Icons.today_outlined),
                title: const Text('查看今日课程'),
                onTap: () {
                  AppHaptics.tap();
                  Navigator.of(ctx).pop();
                  if (hostContext.mounted) _showTodaySheet(hostContext, ref);
                },
              ),
              ListTile(
                leading: const Icon(Icons.school_outlined),
                title: const Text('从教务系统导入'),
                onTap: () {
                  AppHaptics.tap();
                  Navigator.of(ctx).pop();
                  if (hostContext.mounted) {
                    hostContext.push('/import/webview');
                  }
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  void _schedulePageSync(int week, int totalWeeks) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_pageController.hasClients) return;
      if (_animatingTargetPage != null) return;
      final target = week.clamp(1, totalWeeks) - 1;
      if ((_pageController.page ?? target).round() != target) {
        _pageController.jumpToPage(target);
      }
    });
  }

  void _animateToWeek(int week, int totalWeeks) {
    final safeWeek = week.clamp(1, totalWeeks);
    final current = ref.read(selectedWeekProvider);
    if (safeWeek != current) {
      _weekDirection = safeWeek > current ? 1 : -1;
    }
    final targetPage = safeWeek - 1;
    if (!_pageController.hasClients ||
        MediaQuery.of(context).disableAnimations) {
      _animatingTargetPage = null;
      _lastSyncedWeek = safeWeek;
      if (_pageController.hasClients) {
        _pageController.jumpToPage(targetPage);
      } else {
        ref
            .read(selectedWeekProvider.notifier)
            .goTo(safeWeek, totalWeeks: totalWeeks);
      }
      return;
    }

    final currentPage = _pageController.page ?? (safeWeek - 1).toDouble();
    final distance =
        (currentPage - targetPage).abs().ceil().clamp(1, 4).toInt();
    _animatingTargetPage = targetPage;
    _pageController
        .animateToPage(
          targetPage,
          duration: Duration(milliseconds: 220 + distance * 40),
          curve: Curves.easeOutCubic,
        )
        .whenComplete(() {
      if (_animatingTargetPage == targetPage) {
        _animatingTargetPage = null;
      }
    });
  }

  /// 「今日课程」时间线底部弹层：素纸留白 + 调和色条 + 实时响应数据变更。
  Future<void> _showTodaySheet(BuildContext context, WidgetRef ref) async {
    final hostContext = context;

    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (ctx) => Consumer(
        builder: (sheetContext, sheetRef, _) {
          final theme = Theme.of(sheetContext);
          final palette = HormonePalette.of(sheetContext);
          final semester = sheetRef.watch(activeSemesterProvider).value;
          final courses =
              sheetRef.watch(scheduleCoursesProvider).value ?? const <Course>[];
          final sectionTimes = sheetRef.watch(sectionTimesProvider);
          final now = DateTime.now();
          final currentWeek = semester?.weekOn(now) ?? 0;
          final totalWeeks = semester?.totalWeeks ?? 18;
          final inTerm = currentWeek >= 1 && currentWeek <= totalWeeks;
          final slots = inTerm
              ? todayCourseSlots(
                  courses: courses,
                  currentWeek: currentWeek,
                  now: now,
                  sectionTimes: sectionTimes,
                )
              : const <TodayCourseSlot>[];

          final todayLabel = _dayLabels[now.weekday - 1];
          final dateLabel = '${now.month}月${now.day}日';
          final subLabel = currentWeek < 1
              ? '尚未开学 · $dateLabel 周$todayLabel'
              : currentWeek > totalWeeks
                  ? '学期已结束 · $dateLabel 周$todayLabel'
                  : '第 $currentWeek 周 · $dateLabel 周$todayLabel';

          return SafeArea(
            top: false,
            child: SizedBox(
              height: MediaQuery.sizeOf(sheetContext).height * 0.62,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('今日课程', style: theme.textTheme.titleLarge),
                              const SizedBox(height: 3),
                              Text(
                                subLabel,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontFeatures: kTabularFigures,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (inTerm)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: palette.surfaceSubtle,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: palette.cardBorder),
                            ),
                            child: Text(
                              slots.isEmpty ? '今日无课' : '共 ${slots.length} 节',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurface,
                                fontWeight: FontWeight.w600,
                                fontFeatures: kTabularFigures,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  if (slots.isEmpty)
                    Expanded(
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.wb_sunny_outlined,
                              color: theme.colorScheme.onSurfaceVariant,
                              size: 28,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              inTerm ? '今天没有课程安排' : '当前不在教学周内',
                              style: theme.textTheme.titleSmall,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              inTerm ? '好好休息或安排自习计划吧' : '开学后再来看看今日时间线',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    Expanded(
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                        itemCount: slots.length,
                        itemBuilder: (context, i) {
                          final slot = slots[i];
                          return _TodayTimelineTile(
                            slot: slot,
                            clock: _slotClock(slot.course, sectionTimes),
                            isLast: i == slots.length - 1,
                            onTap: () {
                              AppHaptics.cardPress();
                              Navigator.of(ctx).pop();
                              if (hostContext.mounted) {
                                showCourseDetailSheet(
                                  hostContext,
                                  slot.course,
                                  sectionTimes,
                                );
                              }
                            },
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  String _slotClock(Course c, Map<int, SectionTime> sectionTimes) {
    final start = c.startTime ?? sectionTimes[c.startSection]?.startTime;
    final end = c.endTime ?? sectionTimes[c.endSection]?.endTime;
    if (start != null &&
        start.isNotEmpty &&
        end != null &&
        end.isNotEmpty) {
      return '$start - $end';
    }
    return '第${c.startSection}-${c.endSection}节';
  }

  Future<void> _openCourseSearch(BuildContext context, WidgetRef ref) async {
    final activeSemester = ref.read(activeSemesterProvider).valueOrNull;
    final totalWeeks = activeSemester?.totalWeeks ?? 18;
    final currentWeek = activeSemester?.weekOn(ref.read(scheduleDateProvider));
    final course = await showSearch<Course?>(
      context: context,
      delegate: CourseSearchDelegate(ref),
    );
    if (!mounted || course == null) return;
    AppHaptics.cardPress();
    final targetWeek = pickTargetWeekForCourse(
      course.weeks,
      currentWeek: currentWeek,
    );
    final sectionTimes = ref.read(sectionTimesProvider);
    showCourseDetailSheet(
      this.context,
      course,
      sectionTimes,
      onJumpToWeek: targetWeek != null
          ? () {
              AppHaptics.confirm();
              _animateToWeek(targetWeek, totalWeeks);
            }
          : null,
    );
  }

  void _showSemesterPicker(BuildContext context, WidgetRef ref) {
    final hostContext = context;
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (ctx) {
        return Consumer(
          builder: (context, ref, _) {
            final semestersAsync = ref.watch(semestersProvider);
            final active = ref.watch(activeSemesterProvider).value;
            final theme = Theme.of(context);
            final palette = HormonePalette.of(context);

            return semestersAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(36),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => Padding(
                padding: const EdgeInsets.all(20),
                child: Text('加载失败：$e'),
              ),
              data: (semesters) {
                return SafeArea(
                  top: false,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(context).height * 0.65,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 2, 12, 10),
                          child: Row(
                            children: [
                              Text('切换学期', style: theme.textTheme.titleMedium),
                              const Spacer(),
                              TextButton(
                                onPressed: () {
                                  AppHaptics.tap();
                                  Navigator.of(ctx).pop();
                                  if (hostContext.mounted) {
                                    hostContext.push('/semester');
                                  }
                                },
                                child: const Text('管理学期'),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        Flexible(
                          child: ListView.separated(
                            shrinkWrap: true,
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
                            itemCount: semesters.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              final s = semesters[index];
                              final isActive = s.id == active?.id;
                              final week = s.weekOn(DateTime.now());
                              final status = week < 1
                                  ? '未开学'
                                  : week > s.totalWeeks
                                      ? '已结束'
                                      : '第 $week / ${s.totalWeeks} 周';
                              return Material(
                                color: isActive
                                    ? palette.surfaceSubtle
                                    : Colors.transparent,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide(
                                    color: isActive
                                        ? theme.colorScheme.primary
                                        : palette.cardBorder,
                                    width: isActive ? 1.2 : 0.8,
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  onTap: isActive
                                      ? null
                                      : () async {
                                          AppHaptics.confirm();
                                          final repo = ref.read(
                                            semesterRepositoryProvider,
                                          );
                                          await repo.setActive(s.id);
                                          ref.invalidate(
                                            activeSemesterProvider,
                                          );
                                          if (ctx.mounted) {
                                            Navigator.of(ctx).pop();
                                          }
                                        },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          isActive
                                              ? Icons.check_circle_rounded
                                              : Icons.radio_button_unchecked,
                                          size: 19,
                                          color: isActive
                                              ? theme.colorScheme.primary
                                              : theme
                                                  .colorScheme.onSurfaceVariant,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                s.name.isEmpty
                                                    ? '未命名学期'
                                                    : s.name,
                                                style: theme
                                                    .textTheme.titleSmall
                                                    ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                '共 ${s.totalWeeks} 周 · $status',
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                  fontFeatures: kTabularFigures,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (isActive)
                                          Text(
                                            '当前',
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                              color: theme.colorScheme.primary,
                                              fontWeight: FontWeight.w600,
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
              },
            );
          },
        );
      },
    );
  }
}

/// 素雅哑光悬浮加课按钮，支持长按呼出快捷菜单。
class _MinimalActionFab extends StatelessWidget {
  final VoidCallback onPressed;
  final VoidCallback onLongPress;

  const _MinimalActionFab({
    required this.onPressed,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return TactileBounce(
      pressedScale: 0.94,
      child: GestureDetector(
        onLongPress: onLongPress,
        child: Material(
          color: theme.colorScheme.primary,
          elevation: isDark ? 1 : 2,
          shadowColor: Colors.black.withAlpha(isDark ? 90 : 35),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
          clipBehavior: Clip.antiAlias,
          child: Tooltip(
            message: '添加课程（长按更多快捷操作）',
            child: InkWell(
              onTap: onPressed,
              child: SizedBox(
                width: 52,
                height: 52,
                child: Icon(
                  Icons.add_rounded,
                  color: theme.colorScheme.onPrimary,
                  size: 26,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 今日课程时间线条目：纯平哑光卡片 + 调和莫兰迪色条。
class _TodayTimelineTile extends StatelessWidget {
  final TodayCourseSlot slot;
  final String clock;
  final bool isLast;
  final VoidCallback onTap;

  const _TodayTimelineTile({
    required this.slot,
    required this.clock,
    required this.isLast,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);
    final course = slot.course;
    final courseColor = harmonizeCourseAccent(
      Color(course.colorValue),
      theme.brightness,
    );
    final isOngoing = slot.status == CourseStatus.ongoing;
    final isDone = slot.status == CourseStatus.done;

    final meta = [
      if (course.location != null && course.location!.trim().isNotEmpty)
        course.location!.trim(),
      if (course.teacher != null && course.teacher!.trim().isNotEmpty)
        course.teacher!.trim(),
    ];

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 22,
            child: Column(
              children: [
                const SizedBox(height: 15),
                Container(
                  width: isOngoing ? 8.5 : 7,
                  height: isOngoing ? 8.5 : 7,
                  decoration: BoxDecoration(
                    color: isOngoing
                        ? palette.liveAccent
                        : isDone
                            ? theme.colorScheme.outline
                            : courseColor,
                    shape: BoxShape.circle,
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 1,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: palette.cardBorder,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 10),
              child: Opacity(
                opacity: isDone ? 0.58 : 1,
                child: TactileBounce(
                  child: Material(
                    color: isOngoing
                        ? palette.liveAccentSoft
                        : theme.colorScheme.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color:
                            isOngoing ? palette.liveAccent : palette.cardBorder,
                        width: isOngoing ? 1.1 : 0.85,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: onTap,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 3,
                                  height: 13,
                                  decoration: BoxDecoration(
                                    color: courseColor,
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                ),
                                const SizedBox(width: 7),
                                Text(
                                  clock,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: isOngoing
                                        ? palette.liveAccent
                                        : theme.colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: kTabularFigures,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '第${course.startSection}-${course.endSection}节',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontFeatures: kTabularFigures,
                                  ),
                                ),
                                const Spacer(),
                                _StatusChip(status: slot.status),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Text(
                              course.name,
                              style: theme.textTheme.titleSmall,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (meta.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                meta.join(' · '),
                                style: theme.textTheme.bodySmall,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SchedulePagePhysics extends PageScrollPhysics {
  const _SchedulePagePhysics({super.parent});

  @override
  SpringDescription get spring => const SpringDescription(
        mass: 0.85,
        stiffness: 240,
        damping: 30,
      );

  @override
  _SchedulePagePhysics applyTo(ScrollPhysics? ancestor) {
    return _SchedulePagePhysics(parent: buildParent(ancestor));
  }
}

/// 极细 2px 石墨单色进度线 + 哑光赤陶本周锚点。
class _WeekProgressIndicator extends StatelessWidget {
  final PageController controller;
  final int selectedWeek;
  final int totalWeeks;
  final int? currentWeek;

  const _WeekProgressIndicator({
    required this.controller,
    required this.selectedWeek,
    required this.totalWeeks,
    this.currentWeek,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 1, 16, 7),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final trackWidth = constraints.maxWidth;
          final currentRatio = currentWeek != null && totalWeeks > 0
              ? (currentWeek! / totalWeeks).clamp(0.0, 1.0)
              : null;

          return SizedBox(
            height: 6,
            child: AnimatedBuilder(
              animation: controller,
              builder: (context, _) {
                var page = (selectedWeek - 1).toDouble();
                if (controller.hasClients &&
                    controller.position.hasContentDimensions) {
                  page = controller.page ?? page;
                }
                final progress = totalWeeks <= 1
                    ? 1.0
                    : ((page + 1) / totalWeeks).clamp(0.0, 1.0).toDouble();

                return Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: SizedBox(
                        height: 2,
                        width: trackWidth,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ColoredBox(color: palette.cardBorder),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: FractionallySizedBox(
                                widthFactor: progress,
                                heightFactor: 1.0,
                                child: ColoredBox(
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (currentRatio != null)
                      Positioned(
                        left: (trackWidth * currentRatio - 2.5)
                            .clamp(0.0, trackWidth - 5),
                        child: Container(
                          width: 5,
                          height: 5,
                          decoration: BoxDecoration(
                            color: palette.liveAccent,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _WeekSelector extends StatelessWidget {
  final int selectedWeek;
  final int totalWeeks;
  final int weekDirection;
  final bool hasCurrentWeek;
  final bool isCurrentWeek;
  final int? currentWeek;
  final String? termStatusLabel;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final ValueChanged<int>? onJumpToWeek;

  const _WeekSelector({
    required this.selectedWeek,
    required this.totalWeeks,
    required this.weekDirection,
    required this.hasCurrentWeek,
    required this.isCurrentWeek,
    required this.currentWeek,
    required this.termStatusLabel,
    required this.onPrev,
    required this.onNext,
    this.onJumpToWeek,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);
    return SizedBox(
      key: const Key('schedule-week-selector'),
      height: 40,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.chevron_left_rounded, size: 20),
              color: theme.colorScheme.onSurfaceVariant,
              tooltip: '上一周',
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints.tightFor(width: 40, height: 40),
              onPressed: selectedWeek > 1 ? onPrev : null,
            ),
            Expanded(
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: onJumpToWeek != null
                            ? () {
                                AppHaptics.tap();
                                _showWeekPicker(context);
                              }
                            : null,
                        onLongPress: hasCurrentWeek &&
                                !isCurrentWeek &&
                                currentWeek != null &&
                                onJumpToWeek != null
                            ? () {
                                AppHaptics.confirm();
                                onJumpToWeek!(currentWeek!);
                              }
                            : null,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ClipRect(
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 180),
                                  switchInCurve: Curves.easeOutCubic,
                                  switchOutCurve: Curves.easeInCubic,
                                  transitionBuilder: (child, animation) {
                                    final isIncoming = child.key ==
                                        ValueKey('$selectedWeek-$totalWeeks');
                                    final beginY = isIncoming
                                        ? weekDirection * 0.45
                                        : -weekDirection * 0.45;
                                    return FadeTransition(
                                      opacity: animation,
                                      child: SlideTransition(
                                        position: Tween<Offset>(
                                          begin: Offset(0, beginY),
                                          end: Offset.zero,
                                        ).animate(animation),
                                        child: child,
                                      ),
                                    );
                                  },
                                  child: Text(
                                    '第 $selectedWeek / $totalWeeks 周',
                                    key: ValueKey('$selectedWeek-$totalWeeks'),
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      fontFeatures: kTabularFigures,
                                    ),
                                  ),
                                ),
                              ),
                              if (onJumpToWeek != null) ...[
                                const SizedBox(width: 2),
                                Icon(
                                  Icons.unfold_more_rounded,
                                  size: 15,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      if (isCurrentWeek)
                        Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: palette.liveAccentSoft,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '本周',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: palette.liveAccent,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        )
                      else if (termStatusLabel != null)
                        Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: palette.surfaceSubtle,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              termStatusLabel!,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (hasCurrentWeek &&
                !isCurrentWeek &&
                currentWeek != null &&
                onJumpToWeek != null)
              Padding(
                padding: const EdgeInsets.only(right: 2),
                child: Material(
                  color: palette.surfaceSubtle,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                    side: BorderSide(color: palette.cardBorder),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      AppHaptics.confirm();
                      onJumpToWeek!(currentWeek!);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3.5,
                      ),
                      child: Text(
                        '回本周',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            IconButton(
              icon: const Icon(Icons.chevron_right_rounded, size: 20),
              color: theme.colorScheme.onSurfaceVariant,
              tooltip: '下一周',
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints.tightFor(width: 40, height: 40),
              onPressed: selectedWeek < totalWeeks ? onNext : null,
            ),
          ],
        ),
      ),
    );
  }

  void _showWeekPicker(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final palette = HormonePalette.of(ctx);
        return SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 2, 14, 12),
                child: Row(
                  children: [
                    Text('跳转到第几周', style: theme.textTheme.titleMedium),
                    const Spacer(),
                    if (hasCurrentWeek &&
                        !isCurrentWeek &&
                        currentWeek != null)
                      TextButton(
                        onPressed: () {
                          AppHaptics.confirm();
                          Navigator.of(ctx).pop();
                          onJumpToWeek?.call(currentWeek!);
                        },
                        child: Text(
                          '回到第 $currentWeek 周',
                          style: TextStyle(color: palette.liveAccent),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: GridView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 5,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 1.4,
                  ),
                  itemCount: totalWeeks,
                  itemBuilder: (context, i) {
                    final week = i + 1;
                    final isSelected = week == selectedWeek;
                    final isActualCurrent =
                        hasCurrentWeek && week == currentWeek;
                    return Material(
                      color: isSelected
                          ? theme.colorScheme.primary
                          : isActualCurrent
                              ? palette.liveAccentSoft
                              : palette.surfaceSubtle,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: BorderSide(
                          color: isSelected
                              ? theme.colorScheme.primary
                              : isActualCurrent
                                  ? palette.liveAccent
                                  : palette.cardBorder,
                          width: isActualCurrent && !isSelected ? 1.1 : 0.75,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () {
                          Navigator.of(ctx).pop();
                          onJumpToWeek?.call(week);
                        },
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Text(
                              '$week',
                              style: TextStyle(
                                fontFeatures: kTabularFigures,
                                color: isSelected
                                    ? theme.colorScheme.onPrimary
                                    : isActualCurrent
                                        ? palette.liveAccent
                                        : theme.colorScheme.onSurface,
                                fontWeight: isSelected || isActualCurrent
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                              ),
                            ),
                            if (isActualCurrent)
                              Positioned(
                                top: 5,
                                right: 5,
                                child: Container(
                                  width: 4.5,
                                  height: 4.5,
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? theme.colorScheme.onPrimary
                                        : palette.liveAccent,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

enum _ScheduleMenuAction { today, importGuide, settings }

class _ScheduleMenuItem extends StatelessWidget {
  final IconData icon;
  final String label;

  const _ScheduleMenuItem({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 19),
        const SizedBox(width: 12),
        Text(label),
      ],
    );
  }
}

const _dayLabels = ['一', '二', '三', '四', '五', '六', '日'];

class _StatusChip extends StatelessWidget {
  final CourseStatus status;
  const _StatusChip({required this.status});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);
    final (label, color, background) = switch (status) {
      CourseStatus.ongoing => (
          '进行中',
          palette.liveAccent,
          palette.liveAccentSoft,
        ),
      CourseStatus.upcoming => (
          '未开始',
          theme.colorScheme.onSurfaceVariant,
          palette.surfaceSubtle,
        ),
      CourseStatus.done => (
          '已结束',
          theme.colorScheme.onSurfaceVariant,
          Colors.transparent,
        ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
