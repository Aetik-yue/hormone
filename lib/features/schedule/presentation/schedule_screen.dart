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

/// 课程表主页：动态氛围顶栏 + 方向滚轮周选择器 + 流光进度条 + 3D 景深周视图。
class ScheduleScreen extends ConsumerStatefulWidget {
  const ScheduleScreen({super.key});

  @override
  ConsumerState<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends ConsumerState<ScheduleScreen> {
  /// 周次分页控制器（页索引 = 周次 - 1）。
  late PageController _pageController;

  /// 记录最近一次已同步到 PageController 的周次，避免在手势滑动或
  /// animateToPage 过程中误调用 jumpToPage 打断动画。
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
    final palette = HormonePalette.of(context);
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

    // 外部周次变化（异步首屏定位、切学期、跨午夜等）时对齐分页位置；
    // PageView 自身滑动/动画引起的更新不会触发 jumpToPage。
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
        titleSpacing: 14,
        title: TactileBounce(
          pressedScale: 0.95,
          child: Material(
            color: palette.surfaceSubtle,
            borderRadius: BorderRadius.circular(13),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () {
                AppHaptics.tap();
                _showSemesterPicker(context, ref);
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: palette.cardBorder, width: 0.8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        gradient: harmonizedAccentGradient(
                          theme.colorScheme.primary,
                          brightness: theme.brightness,
                          hueShift: 20,
                        ),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        semesterName.isEmpty ? '未命名学期' : semesterName,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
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
      body: Stack(
        children: [
          // 随周次滑动实时漂移的氛围流光背景，赋予顶栏灵动光影层次。
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 112,
            child: IgnorePointer(
              child: _AmbientWeekAurora(
                controller: _pageController,
                selectedWeek: selectedWeek,
                totalWeeks: totalWeeks,
              ),
            ),
          ),
          Column(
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
                    // 3D 景深卡片轮播：拖拽时产生自然的轻微透视倾角、缩放与透明差，
                    // WeekView 本体作为 child 不随帧重建，保持高刷顺滑。
                    return AnimatedBuilder(
                      animation: _pageController,
                      child: page,
                      builder: (context, child) {
                        var currentPage = index.toDouble();
                        if (_pageController.hasClients &&
                            _pageController.position.hasContentDimensions) {
                          currentPage = _pageController.page ?? currentPage;
                        }
                        final delta = (currentPage - index)
                            .clamp(-1.0, 1.0)
                            .toDouble();
                        final distance = delta.abs();
                        if (distance < 0.001) return child!;

                        final perspective = Matrix4.identity()
                          ..setEntry(3, 2, 0.0008)
                          ..rotateY(delta * -0.045);
                        return Transform(
                          alignment: Alignment.center,
                          transform: perspective,
                          child: Transform.scale(
                            scale: 1 - distance * 0.028,
                            alignment: Alignment.center,
                            child: Opacity(
                              opacity: 1 - distance * 0.14,
                              child: child,
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: _GradientActionFab(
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

  /// 长按右下角按钮呼出快捷面板：一触直达常用高频操作。
  void _showQuickActionsSheet(BuildContext context, WidgetRef ref) {
    final hostContext = context;
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final palette = HormonePalette.of(ctx);
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('快捷操作', style: theme.textTheme.titleMedium),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _QuickActionCard(
                        icon: Icons.add_rounded,
                        label: '手动添加',
                        accent: theme.colorScheme.primary,
                        index: 0,
                        onTap: () {
                          Navigator.of(ctx).pop();
                          if (hostContext.mounted) {
                            hostContext.push('/course/edit');
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickActionCard(
                        icon: Icons.today_rounded,
                        label: '今日课程',
                        accent: palette.liveAccent,
                        index: 1,
                        onTap: () {
                          Navigator.of(ctx).pop();
                          if (hostContext.mounted) {
                            _showTodaySheet(hostContext, ref);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickActionCard(
                        icon: Icons.school_outlined,
                        label: '教务导入',
                        accent: AppColors.success,
                        index: 2,
                        onTap: () {
                          Navigator.of(ctx).pop();
                          if (hostContext.mounted) {
                            hostContext.push('/import/webview');
                          }
                        },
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

  /// 所有显式跳周都使用同一套动画；距离越远动画略长，但设置上限避免拖沓。
  /// 系统要求减少动态效果时直接跳转，尊重无障碍偏好。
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
          duration: Duration(milliseconds: 230 + distance * 45),
          curve: Curves.easeOutQuint,
        )
        .whenComplete(() {
      if (_animatingTargetPage == targetPage) {
        _animatingTargetPage = null;
      }
    });
  }

  /// 「今日课程」时间线底部弹层：响应式监听数据变化，卡片错峰入场。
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
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              gradient: slots.isEmpty
                                  ? null
                                  : harmonizedAccentGradient(
                                      theme.colorScheme.primary,
                                      brightness: theme.brightness,
                                    ),
                              color:
                                  slots.isEmpty ? palette.surfaceSubtle : null,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              slots.isEmpty ? '今日无课' : '共 ${slots.length} 节',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: slots.isEmpty
                                    ? theme.colorScheme.onSurfaceVariant
                                    : theme.colorScheme.onPrimary,
                                fontWeight: FontWeight.w700,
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
                        child: StaggeredEntrance(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 60,
                                height: 60,
                                decoration: BoxDecoration(
                                  gradient: harmonizedAccentGradient(
                                    theme.colorScheme.primary,
                                    brightness: theme.brightness,
                                    hueShift: 22,
                                  ),
                                  borderRadius: BorderRadius.circular(18),
                                ),
                                child: Icon(
                                  Icons.wb_sunny_outlined,
                                  color: theme.colorScheme.onPrimary,
                                  size: 28,
                                ),
                              ),
                              const SizedBox(height: 12),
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
                      ),
                    )
                  else
                    Expanded(
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                        itemCount: slots.length,
                        itemBuilder: (context, i) {
                          final slot = slots[i];
                          return StaggeredEntrance(
                            index: i,
                            stepDelay: const Duration(milliseconds: 42),
                            child: _TodayTimelineTile(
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

  /// 弹出课程搜索，选中后展示详情并支持跳到该课最近的教学周。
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
                              TextButton.icon(
                                onPressed: () {
                                  AppHaptics.tap();
                                  Navigator.of(ctx).pop();
                                  if (hostContext.mounted) {
                                    hostContext.push('/semester');
                                  }
                                },
                                icon: const Icon(Icons.tune_rounded, size: 17),
                                label: const Text('管理'),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        Flexible(
                          child: ListView.separated(
                            shrinkWrap: true,
                            padding: const EdgeInsets.fromLTRB(14, 10, 14, 16),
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
                              return StaggeredEntrance(
                                index: index,
                                stepDelay: const Duration(milliseconds: 35),
                                child: TactileBounce(
                                  child: Material(
                                    color: isActive
                                        ? theme.colorScheme.primaryContainer
                                            .withAlpha(
                                            theme.brightness == Brightness.dark
                                                ? 110
                                                : 140,
                                          )
                                        : palette.surfaceSubtle.withAlpha(140),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                      side: BorderSide(
                                        color: isActive
                                            ? theme.colorScheme.primary
                                            : palette.cardBorder,
                                        width: isActive ? 1.4 : 0.8,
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
                                                  : Icons
                                                      .radio_button_unchecked,
                                              size: 20,
                                              color: isActive
                                                  ? theme.colorScheme.primary
                                                  : theme.colorScheme
                                                      .onSurfaceVariant,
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
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    '共 ${s.totalWeeks} 周 · $status',
                                                    style: theme
                                                        .textTheme.bodySmall
                                                        ?.copyWith(
                                                      fontFeatures:
                                                          kTabularFigures,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            if (isActive)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 9,
                                                  vertical: 3,
                                                ),
                                                decoration: BoxDecoration(
                                                  gradient:
                                                      harmonizedAccentGradient(
                                                    theme.colorScheme.primary,
                                                    brightness:
                                                        theme.brightness,
                                                  ),
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                    999,
                                                  ),
                                                ),
                                                child: Text(
                                                  '当前',
                                                  style: theme
                                                      .textTheme.labelSmall
                                                      ?.copyWith(
                                                    color: theme
                                                        .colorScheme.onPrimary,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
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

/// 随周次分页实时移动光斑位置的氛围顶栏渐变背景。
class _AmbientWeekAurora extends StatelessWidget {
  final PageController controller;
  final int selectedWeek;
  final int totalWeeks;

  const _AmbientWeekAurora({
    required this.controller,
    required this.selectedWeek,
    required this.totalWeeks,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        var page = (selectedWeek - 1).toDouble();
        if (controller.hasClients && controller.position.hasContentDimensions) {
          page = controller.page ?? page;
        }
        final ratio = totalWeeks <= 1
            ? 0.5
            : (page / (totalWeeks - 1)).clamp(0.0, 1.0);
        final centerX = -0.8 + 1.6 * ratio;

        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(centerX, -1.2),
              radius: 1.5,
              colors: [
                theme.colorScheme.primary.withAlpha(isDark ? 42 : 28),
                palette.liveAccent.withAlpha(isDark ? 20 : 14),
                Colors.transparent,
              ],
              stops: const [0.0, 0.55, 1.0],
            ),
          ),
        );
      },
    );
  }
}

/// 带渐变光晕与弹性按压的悬浮加课按钮，支持长按打开快捷操作。
class _GradientActionFab extends StatelessWidget {
  final VoidCallback onPressed;
  final VoidCallback onLongPress;

  const _GradientActionFab({
    required this.onPressed,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final isDark = theme.brightness == Brightness.dark;

    return TactileBounce(
      pressedScale: 0.9,
      child: GestureDetector(
        onLongPress: onLongPress,
        child: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            gradient: harmonizedAccentGradient(
              primary,
              brightness: theme.brightness,
              hueShift: 22,
            ),
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: primary.withAlpha(isDark ? 115 : 95),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: Tooltip(
              message: '添加课程（长按更多快捷操作）',
              child: InkWell(
                onTap: onPressed,
                splashColor: Colors.white.withAlpha(55),
                child: Icon(
                  Icons.add_rounded,
                  color: theme.colorScheme.onPrimary,
                  size: 28,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickActionCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color accent;
  final int index;
  final VoidCallback onTap;

  const _QuickActionCard({
    required this.icon,
    required this.label,
    required this.accent,
    required this.index,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);
    return StaggeredEntrance(
      index: index,
      stepDelay: const Duration(milliseconds: 45),
      curve: Curves.easeOutBack,
      child: TactileBounce(
        child: Material(
          color: palette.surfaceSubtle.withAlpha(170),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: palette.cardBorder),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              AppHaptics.cardPress();
              onTap();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      gradient: harmonizedAccentGradient(
                        accent,
                        brightness: theme.brightness,
                      ),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(icon, color: Colors.white, size: 22),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    label,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurface,
                      fontWeight: FontWeight.w700,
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

/// 今日课程时间线条目：左侧竖向时间轴 + 右侧渐层课程卡片。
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
    final courseColor = Color(course.colorValue);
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
            width: 24,
            child: Column(
              children: [
                const SizedBox(height: 14),
                Container(
                  width: isOngoing ? 11 : 9,
                  height: isOngoing ? 11 : 9,
                  decoration: BoxDecoration(
                    color: isOngoing
                        ? palette.liveAccent
                        : isDone
                            ? theme.colorScheme.outline
                            : courseColor,
                    shape: BoxShape.circle,
                    boxShadow: isOngoing
                        ? [
                            BoxShadow(
                              color: palette.liveAccent.withAlpha(130),
                              blurRadius: 7,
                              spreadRadius: 1.5,
                            ),
                          ]
                        : null,
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 1.5,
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
                opacity: isDone ? 0.62 : 1,
                child: TactileBounce(
                  child: Material(
                    color: isOngoing
                        ? palette.liveAccentSoft.withAlpha(
                            theme.brightness == Brightness.dark ? 65 : 44,
                          )
                        : theme.colorScheme.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color:
                            isOngoing ? palette.liveAccent : palette.cardBorder,
                        width: isOngoing ? 1.35 : 1,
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
                                  width: 4,
                                  height: 14,
                                  decoration: BoxDecoration(
                                    gradient: harmonizedAccentGradient(
                                      courseColor,
                                      brightness: theme.brightness,
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                    ),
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
                                    fontWeight: FontWeight.w700,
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
                            const SizedBox(height: 6),
                            Text(
                              course.name,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (meta.isNotEmpty) ...[
                              const SizedBox(height: 3),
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

/// 更轻、更快收敛的分页弹簧，并在 Android 上保留自然的边界回弹。
class _SchedulePagePhysics extends PageScrollPhysics {
  const _SchedulePagePhysics({super.parent});

  @override
  SpringDescription get spring => const SpringDescription(
        mass: 0.82,
        stiffness: 240,
        damping: 28,
      );

  @override
  _SchedulePagePhysics applyTo(ScrollPhysics? ancestor) {
    return _SchedulePagePhysics(parent: buildParent(ancestor));
  }
}

/// 与 PageController 逐帧联动的流光渐变进度线，同时标出真实当前周的珊瑚红锚点。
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
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final trackWidth = constraints.maxWidth;
          final currentRatio = currentWeek != null && totalWeeks > 0
              ? (currentWeek! / totalWeeks).clamp(0.0, 1.0)
              : null;

          return SizedBox(
            height: 7,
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
                        height: 3.5,
                        width: trackWidth,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ColoredBox(
                              color: theme.colorScheme.outlineVariant
                                  .withAlpha(115),
                            ),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: FractionallySizedBox(
                                widthFactor: progress,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        theme.colorScheme.primary,
                                        Color.lerp(
                                          theme.colorScheme.primary,
                                          palette.liveAccent,
                                          0.48,
                                        )!,
                                        palette.liveAccent,
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (currentRatio != null)
                      Positioned(
                        left: (trackWidth * currentRatio - 3.5)
                            .clamp(0.0, trackWidth - 7),
                        child: Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: palette.liveAccent,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: theme.scaffoldBackgroundColor,
                              width: 1.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: palette.liveAccent.withAlpha(130),
                                blurRadius: 5,
                              ),
                            ],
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
            TactileBounce(
              pressedScale: 0.86,
              enabled: selectedWeek > 1,
              child: IconButton(
                icon: const Icon(Icons.chevron_left_rounded, size: 22),
                color: theme.colorScheme.primary,
                tooltip: '上一周',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(
                  width: 40,
                  height: 40,
                ),
                onPressed: selectedWeek > 1 ? onPrev : null,
              ),
            ),
            Expanded(
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TactileBounce(
                        pressedScale: 0.94,
                        child: Material(
                          color: Colors.transparent,
                          borderRadius: BorderRadius.circular(999),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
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
                                horizontal: 10,
                                vertical: 5,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  // 方向性上下滚动翻牌动效，前进向上翻、后退向下翻。
                                  ClipRect(
                                    child: AnimatedSwitcher(
                                      duration:
                                          const Duration(milliseconds: 220),
                                      switchInCurve: Curves.easeOutCubic,
                                      switchOutCurve: Curves.easeInCubic,
                                      transitionBuilder: (child, animation) {
                                        final isIncoming = child.key ==
                                            ValueKey(
                                              '$selectedWeek-$totalWeeks',
                                            );
                                        final beginY = isIncoming
                                            ? weekDirection * 0.55
                                            : -weekDirection * 0.55;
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
                                        key: ValueKey(
                                          '$selectedWeek-$totalWeeks',
                                        ),
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          fontFeatures: kTabularFigures,
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (onJumpToWeek != null) ...[
                                    const SizedBox(width: 2),
                                    Icon(
                                      Icons.unfold_more_rounded,
                                      size: 16,
                                      color: theme.colorScheme.primary,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        transitionBuilder: (child, anim) => FadeTransition(
                          opacity: anim,
                          child: ScaleTransition(
                            scale: Tween<double>(begin: 0.85, end: 1).animate(
                              CurvedAnimation(
                                parent: anim,
                                curve: Curves.easeOutBack,
                              ),
                            ),
                            child: child,
                          ),
                        ),
                        child: isCurrentWeek
                            ? Padding(
                                key: const ValueKey('badge-current-week'),
                                padding: const EdgeInsets.only(left: 4),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7.5,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: palette.liveAccentSoft,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 5,
                                        height: 5,
                                        decoration: BoxDecoration(
                                          color: palette.liveAccent,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        '本周',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                          color: palette.liveAccent,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : termStatusLabel != null
                                ? Padding(
                                    key: ValueKey('badge-$termStatusLabel'),
                                    padding: const EdgeInsets.only(left: 4),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: palette.surfaceSubtle,
                                        borderRadius:
                                            BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        termStatusLabel!,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  )
                                : const SizedBox.shrink(
                                    key: ValueKey('badge-none'),
                                  ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: ScaleTransition(
                  scale: Tween<double>(begin: 0.82, end: 1).animate(
                    CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
                  ),
                  child: child,
                ),
              ),
              child: hasCurrentWeek &&
                      !isCurrentWeek &&
                      currentWeek != null &&
                      onJumpToWeek != null
                  ? Padding(
                      key: const ValueKey('return-to-current'),
                      padding: const EdgeInsets.only(right: 2),
                      child: TactileBounce(
                        pressedScale: 0.92,
                        child: Material(
                          color: Colors.transparent,
                          borderRadius: BorderRadius.circular(999),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () {
                              AppHaptics.confirm();
                              onJumpToWeek!(currentWeek!);
                            },
                            child: Ink(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                gradient: harmonizedAccentGradient(
                                  theme.colorScheme.primary,
                                  brightness: theme.brightness,
                                  hueShift: 18,
                                ),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '回本周',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onPrimary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(key: ValueKey('no-return')),
            ),
            TactileBounce(
              pressedScale: 0.86,
              enabled: selectedWeek < totalWeeks,
              child: IconButton(
                icon: const Icon(Icons.chevron_right_rounded, size: 22),
                color: theme.colorScheme.primary,
                tooltip: '下一周',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(
                  width: 40,
                  height: 40,
                ),
                onPressed: selectedWeek < totalWeeks ? onNext : null,
              ),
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
                      TextButton.icon(
                        onPressed: () {
                          AppHaptics.confirm();
                          Navigator.of(ctx).pop();
                          onJumpToWeek?.call(currentWeek!);
                        },
                        icon: Icon(
                          Icons.my_location_rounded,
                          size: 16,
                          color: palette.liveAccent,
                        ),
                        label: Text(
                          '第 $currentWeek 周（本周）',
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
                    return StaggeredEntrance(
                      index: i,
                      stepDelay: const Duration(milliseconds: 14),
                      duration: const Duration(milliseconds: 220),
                      offsetY: 8,
                      beginScale: 0.88,
                      curve: Curves.easeOutBack,
                      child: TactileBounce(
                        pressedScale: 0.9,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: isSelected
                                ? harmonizedAccentGradient(
                                    theme.colorScheme.primary,
                                    brightness: theme.brightness,
                                    hueShift: 20,
                                  )
                                : null,
                            color: isSelected
                                ? null
                                : isActualCurrent
                                    ? palette.liveAccentSoft
                                    : palette.surfaceSubtle.withAlpha(155),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isSelected
                                  ? Colors.transparent
                                  : isActualCurrent
                                      ? palette.liveAccent
                                      : palette.cardBorder,
                              width: isActualCurrent && !isSelected ? 1.3 : 0.8,
                            ),
                            boxShadow: isSelected
                                ? [
                                    BoxShadow(
                                      color: theme.colorScheme.primary
                                          .withAlpha(85),
                                      blurRadius: 8,
                                      offset: const Offset(0, 3),
                                    ),
                                  ]
                                : null,
                          ),
                          child: Material(
                            color: Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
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
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                  if (isActualCurrent)
                                    Positioned(
                                      top: 5,
                                      right: 5,
                                      child: Container(
                                        width: 5,
                                        height: 5,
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
                          ),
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
        Icon(icon, size: 20),
        const SizedBox(width: 12),
        Text(label),
      ],
    );
  }
}

const _dayLabels = ['一', '二', '三', '四', '五', '六', '日'];

/// 今日课程时间线的状态标签。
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
          theme.colorScheme.primary,
          theme.colorScheme.primaryContainer.withAlpha(155),
        ),
      CourseStatus.done => (
          '已结束',
          theme.colorScheme.onSurfaceVariant,
          palette.surfaceSubtle,
        ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
