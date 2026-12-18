import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hormone/features/semester/application/semester_providers.dart';

/// 午夜或从后台返回时刷新，避免课表停留在昨天。
final scheduleDateProvider = Provider<DateTime>((ref) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
});

/// 仅当学期或当前教学周变化时重置分页，保留日常浏览位置。
final selectedWeekProvider = StateNotifierProvider<SelectedWeekNotifier, int>((
  ref,
) {
  final semester = ref.watch(
    activeSemesterProvider.select((s) => s.valueOrNull),
  );
  final week = ref.watch(
    scheduleDateProvider.select(
      (today) => semester?.weekOn(today).clamp(1, semester.totalWeeks) ?? 1,
    ),
  );
  return SelectedWeekNotifier(week);
});

class SelectedWeekNotifier extends StateNotifier<int> {
  SelectedWeekNotifier(super.state);

  /// 手动跳转到指定周（用户操作或小组件深链）。
  /// 周次会被钳制到 [1, totalWeeks] 范围内。
  void goTo(int week, {int totalWeeks = 999}) {
    final clamped = week < 1 ? 1 : (week > totalWeeks ? totalWeeks : week);
    state = clamped;
  }

  void nextWeek(int totalWeeks) => goTo(state < totalWeeks ? state + 1 : state);

  void prevWeek() => goTo(state > 1 ? state - 1 : state);
}
