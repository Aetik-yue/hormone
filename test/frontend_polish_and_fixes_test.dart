import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hormone/core/models/course.dart';
import 'package:hormone/core/models/semester.dart';
import 'package:hormone/core/theme/app_theme.dart';
import 'package:hormone/data/app_database.dart' as db;
import 'package:hormone/data/providers/database_providers.dart';
import 'package:hormone/data/repositories/backup_repository.dart';
import 'package:hormone/data/repositories/course_repository.dart';
import 'package:hormone/features/course/application/course_form_provider.dart';
import 'package:hormone/features/course/presentation/course_edit_screen.dart';
import 'package:hormone/features/schedule/application/schedule_providers.dart';
import 'package:hormone/features/schedule/domain/schedule_helpers.dart';
import 'package:hormone/features/schedule/presentation/schedule_screen.dart';
import 'package:hormone/features/schedule/presentation/week_view.dart';
import 'package:hormone/features/semester/application/semester_providers.dart';
import 'package:hormone/features/settings/application/section_times_provider.dart';
import 'package:hormone/features/settings/application/theme_mode_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Course.copyWith 与表单清理修复', () {
    test('copyWith 传入 null 时正确清空可空字段', () {
      const course = Course(
        id: 'c1',
        semesterId: 's1',
        name: '高等数学',
        teacher: '张老师',
        location: '教三-201',
        dayOfWeek: 1,
        startSection: 1,
        endSection: 2,
        startTime: '08:00',
        endTime: '09:40',
        notes: '带课本',
      );

      final cleared = course.copyWith(
        teacher: null,
        location: null,
        startTime: null,
        endTime: null,
        notes: null,
      );

      expect(cleared.teacher, isNull);
      expect(cleared.location, isNull);
      expect(cleared.startTime, isNull);
      expect(cleared.endTime, isNull);
      expect(cleared.notes, isNull);
      expect(cleared.name, '高等数学');
    });

    test('CourseFormNotifier 清空字段并修改节次时同步清除旧钟点', () async {
      final database = db.AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final notifier = CourseFormNotifier(CourseRepository(database));
      addTearDown(notifier.dispose);

      notifier.init(
        const Course(
          id: 'c1',
          semesterId: 's1',
          name: '大学物理',
          teacher: '李教授',
          location: '理学院 102',
          dayOfWeek: 2,
          startSection: 1,
          endSection: 2,
          startTime: '08:00',
          endTime: '09:40',
          weeks: [1, 2],
          notes: '实验课',
        ),
      );

      notifier.setTeacher('');
      notifier.setLocation('');
      notifier.setNotes('');
      notifier.setStartSection(5);

      expect(notifier.state.teacher, isNull);
      expect(notifier.state.location, isNull);
      expect(notifier.state.notes, isNull);
      expect(notifier.state.startSection, 5);
      expect(notifier.state.endSection, 5);
      expect(notifier.state.startTime, isNull);
      expect(notifier.state.endTime, isNull);
    });
  });

  group('课表布局与时段算法', () {
    Course makeCourse(String id, int start, int end) => Course(
          id: id,
          semesterId: 's',
          name: '课程$id',
          dayOfWeek: 1,
          startSection: start,
          endSection: end,
          weeks: const [1],
        );

    test('layoutDayCourses 将冲突课程自动并排分列，无冲突课程保持整列', () {
      final courses = [
        makeCourse('a', 1, 2),
        makeCourse('b', 2, 3),
        makeCourse('c', 3, 4), // 与 a 不冲突，可复用列 0
        makeCourse('d', 7, 8), // 独立无冲突
      ];
      final placements = layoutDayCourses(courses);
      final byId = {for (final p in placements) p.course.id: p};

      expect(byId['a']!.columnCount, 2);
      expect(byId['b']!.columnCount, 2);
      expect(byId['c']!.columnCount, 2);
      expect(byId['a']!.columnIndex, 0);
      expect(byId['b']!.columnIndex, 1);
      expect(byId['c']!.columnIndex, 0);

      expect(byId['d']!.columnCount, 1);
      expect(byId['d']!.columnIndex, 0);
    });

    test('findPeriodBreakSections 识别午休与晚休分界节次', () {
      final defaultTimes = {
        1: const SectionTime('08:00', 45),
        2: const SectionTime('08:55', 45),
        3: const SectionTime('10:00', 45),
        4: const SectionTime('10:55', 45),
        5: const SectionTime('14:00', 45),
        6: const SectionTime('14:55', 45),
        7: const SectionTime('16:00', 45),
        8: const SectionTime('16:55', 45),
        9: const SectionTime('19:00', 45),
      };
      expect(findPeriodBreakSections(defaultTimes), {4, 8});
    });

    test('computeCurrentTimeOffset 在首节前/末节后返回 null，课中精确插值', () {
      final times = {
        1: const SectionTime('08:00', 45),
        2: const SectionTime('08:55', 45),
      };
      expect(
        computeCurrentTimeOffset(
          now: DateTime(2026, 9, 1, 7, 30),
          sectionTimes: times,
          sectionHeight: 60,
          totalSections: 2,
        ),
        isNull,
      );
      expect(
        computeCurrentTimeOffset(
          now: DateTime(2026, 9, 1, 10, 0),
          sectionTimes: times,
          sectionHeight: 60,
          totalSections: 2,
        ),
        isNull,
      );
      // 08:22.5 ≈ 08:22 -> 22/45 * 60
      final mid = computeCurrentTimeOffset(
        now: DateTime(2026, 9, 1, 8, 22),
        sectionTimes: times,
        sectionHeight: 60,
        totalSections: 2,
      );
      expect(mid, closeTo(22 / 45 * 60, 0.01));
    });

    test('pickTargetWeekForCourse 优先选择不早于当前周的最近教学周', () {
      expect(
        pickTargetWeekForCourse([9, 3, 6, 12], currentWeek: 5),
        6,
      );
      expect(
        pickTargetWeekForCourse([2, 4], currentWeek: 10),
        2,
      );
      expect(pickTargetWeekForCourse(const [], currentWeek: 3), isNull);
    });
  });

  group('备份容错与主题异步竞态修复', () {
    test('BackupFile.parse 跳过越界课程而不抛 AssertionError', () {
      final payload = jsonEncode({
        'app': 'hormone',
        'semesters': [
          {
            'id': 's1',
            'name': '2026 秋',
            'startDate': '2026-09-01T00:00:00.000',
            'totalWeeks': 18,
            'isActive': true,
            'courses': [
              {
                'id': 'bad-day',
                'name': '坏星期',
                'dayOfWeek': 9,
                'startSection': 1,
                'endSection': 2,
              },
              {
                'id': 'bad-section',
                'name': '坏节次',
                'dayOfWeek': 1,
                'startSection': 4,
                'endSection': 2,
              },
              {
                'id': 'ok',
                'name': '正常课程',
                'dayOfWeek': 3,
                'startSection': 1,
                'endSection': 2,
                'weeks': [1, 2],
              },
            ],
          },
        ],
      });

      final parsed = BackupFile.parse(payload);
      expect(parsed.coursesBySemester['s1']!.map((c) => c.id), ['ok']);
    });

    test('ThemeModeNotifier 用户立即切换主题不会被延迟加载覆盖', () async {
      SharedPreferences.setMockInitialValues({
        'theme_mode': ThemeMode.light.index,
      });
      final notifier = ThemeModeNotifier();
      addTearDown(notifier.dispose);

      // 在构造函数异步 _load 完成前立刻由用户设置深色。
      await notifier.setThemeMode(ThemeMode.dark);
      await pumpEventQueue();

      expect(notifier.state, ThemeMode.dark);
    });
  });

  group('周视图与主界面回归测试', () {
    testWidgets('冲突课程在 WeekView 中左右并排展示且不互相覆盖', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final semester = Semester(
        id: 's1',
        name: '2026 秋',
        startDate: DateTime(2026, 8, 31),
        totalWeeks: 18,
      );
      const c1 = Course(
        id: 'conflict-1',
        semesterId: 's1',
        name: '线性代数',
        dayOfWeek: 1,
        startSection: 1,
        endSection: 2,
        weeks: [1],
      );
      const c2 = Course(
        id: 'conflict-2',
        semesterId: 's1',
        name: '大学英语',
        dayOfWeek: 1,
        startSection: 1,
        endSection: 2,
        weeks: [1],
      );

      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeSemesterProvider.overrideWith((ref) async => semester),
            scheduleCoursesProvider.overrideWith(
              (ref) => Stream.value(const [c1, c2]),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(body: WeekView(selectedWeek: 1)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final rect1 = tester.getRect(find.byKey(const ValueKey('conflict-1')));
      final rect2 = tester.getRect(find.byKey(const ValueKey('conflict-2')));
      expect(rect1.right, lessThanOrEqualTo(rect2.left));
      expect(tester.takeException(), isNull);
    });

    testWidgets('跨多周跳转完整到达目标周且不会被中途打断', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final database = db.AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);

      final semester = Semester(
        id: 's1',
        name: '测试学期',
        startDate: DateTime(2026, 8, 31),
        totalWeeks: 18,
        currentWeekOverride: 1,
      );

      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(database),
            activeSemesterProvider.overrideWith((ref) async => semester),
            scheduleCoursesProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const ScheduleScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 打开周次选择器并跳到第 10 周（跨越 9 页）。
      await tester.tap(find.text('第 1 / 18 周'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('10'));
      await tester.pumpAndSettle();

      final pageView = tester.widget<PageView>(find.byType(PageView));
      expect(pageView.controller!.page!.round(), 9);
      expect(find.text('第 10 / 18 周'), findsOneWidget);
      expect(find.text('回本周'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('未开学时不显示无效的回本周按钮，显示未开学状态标签', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final database = db.AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);

      final semester = Semester(
        id: 's1',
        name: '未来学期',
        startDate: DateTime(2027, 3, 1),
        totalWeeks: 18,
      );

      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(database),
            scheduleDateProvider.overrideWithValue(DateTime(2027, 2, 1)),
            activeSemesterProvider.overrideWith((ref) async => semester),
            scheduleCoursesProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const ScheduleScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('未开学'), findsOneWidget);
      expect(find.text('回本周'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('空白节次轻点出现 + 幽灵格，再点直达预填星期与节次的编辑页', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final database = db.AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);

      final semester = Semester(
        id: 's1',
        name: '2026 秋',
        startDate: DateTime(2026, 8, 31),
        totalWeeks: 18,
      );
      // 周一放一门课，确保展示完整周视图网格而非空状态。
      const monCourse = Course(
        id: 'mon-1',
        semesterId: 's1',
        name: '高等数学',
        dayOfWeek: 1,
        startSection: 1,
        endSection: 2,
        weeks: [1],
      );

      CourseQuickCreateDraft? receivedDraft;
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, __) => const Scaffold(body: WeekView(selectedWeek: 1)),
          ),
          GoRoute(
            path: '/course/edit',
            builder: (_, state) {
              receivedDraft = state.extra as CourseQuickCreateDraft?;
              return CourseEditScreen(quickDraft: receivedDraft);
            },
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(database),
            activeSemesterProvider.overrideWith((ref) async => semester),
            scheduleCoursesProvider.overrideWith(
              (ref) => Stream.value(const [monCourse]),
            ),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 计算周三第 3 节的网格位置：时间轴 40px + 每列 (390-40)/7 = 50px。
      final scrollRect = tester.getRect(
        find.byKey(const Key('week-view-vertical-scroll')),
      );
      final wedSec3 = Offset(
        scrollRect.left + 40 + 2.5 * ((scrollRect.width - 40) / 7),
        scrollRect.top + 2.5 * 56,
      );

      // 第一次轻点弹出 + 幽灵格。
      await tester.tapAt(wedSec3);
      await tester.pumpAndSettle();
      final ghost = find.byKey(const ValueKey('empty-slot-ghost-3-3'));
      expect(ghost, findsOneWidget);

      // 再点幽灵格直达编辑页并预填周三第 3-4 节。
      await tester.tap(ghost);
      await tester.pumpAndSettle();
      expect(receivedDraft, isNotNull);
      expect(receivedDraft!.dayOfWeek, 3);
      expect(receivedDraft!.startSection, 3);
      expect(receivedDraft!.endSection, 4);
      expect(find.text('添加课程'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
