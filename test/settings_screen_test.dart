import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hormone/core/models/course.dart';
import 'package:hormone/core/models/semester.dart';
import 'package:hormone/core/theme/app_theme.dart';
import 'package:hormone/features/schedule/application/schedule_providers.dart';
import 'package:hormone/features/semester/application/semester_providers.dart';
import 'package:hormone/features/settings/application/theme_mode_provider.dart';
import 'package:hormone/features/settings/presentation/settings_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final semester = Semester(
    id: 's1',
    name: '2026 秋学期',
    startDate: DateTime(2026, 8, 31),
    totalWeeks: 18,
    currentWeekOverride: 4,
  );
  const sampleCourses = [
    Course(
      id: 'c1',
      semesterId: 's1',
      name: '高等数学',
      dayOfWeek: 1,
      startSection: 1,
      endSection: 2,
      weeks: [1, 2, 3, 4],
    ),
    Course(
      id: 'c2',
      semesterId: 's1',
      name: '大学英语',
      dayOfWeek: 3,
      startSection: 3,
      endSection: 4,
      weeks: [1, 2, 3, 4],
    ),
  ];

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'Hormone',
      packageName: 'com.aetikyue.hormone',
      version: '1.3.0',
      buildNumber: '27',
      buildSignature: 'test',
    );
  });

  Future<ProviderContainer> pumpSettings(
    WidgetTester tester, {
    required ThemeData theme,
    Size size = const Size(390, 844),
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = ProviderContainer(
      overrides: [
        scheduleDateProvider.overrideWithValue(DateTime(2026, 9, 21)),
        activeSemesterProvider.overrideWith((ref) async => semester),
        scheduleCoursesProvider.overrideWith(
          (ref) => Stream.value(sampleCourses),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: theme,
          home: const SettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('设置页展示学期实时概览、双列 Bento 瓷砖并支持可视化切换深浅主题', (tester) async {
    final container = await pumpSettings(tester, theme: AppTheme.light);

    expect(find.text('2026 秋学期'), findsOneWidget);
    expect(find.textContaining('第 4 / 18 周'), findsOneWidget);
    expect(find.textContaining('2 门课程'), findsOneWidget);
    expect(find.text('自定义节次时间'), findsOneWidget);
    expect(find.text('08:00 起 · 12 节'), findsOneWidget);
    expect(find.text('从教务系统导入'), findsOneWidget);
    expect(find.text('深色模式'), findsOneWidget);

    await tester.tap(find.text('深色模式'));
    await tester.pumpAndSettle();
    expect(container.read(themeModeProvider), ThemeMode.dark);
    expect(tester.takeException(), isNull);
  });

  testWidgets('小屏与两倍系统字号下设置页在深色模式全程滚动无溢出', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearAllTestValues);

    await pumpSettings(
      tester,
      theme: AppTheme.dark,
      size: const Size(320, 720),
    );

    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.textContaining('纯粹、轻盈的大学课程表'),
      260,
      scrollable: scrollable,
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('纯粹、轻盈的大学课程表'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
