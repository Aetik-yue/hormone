import 'package:hormone/core/utils/week_calculator.dart';

/// 学期。用于推算当前周与周次切换。
class Semester {
  final String id;
  final String name;
  final DateTime startDate; // 开学第一天
  final int totalWeeks;
  final int? currentWeekOverride; // 手动覆盖当前周（调课/假期）

  const Semester({
    required this.id,
    required this.name,
    required this.startDate,
    required this.totalWeeks,
    this.currentWeekOverride,
  });

  int weekOn(DateTime today) =>
      currentWeekOverride?.clamp(1, totalWeeks) ??
      computeCurrentWeek(startDate, today);

  /// 手动指定当前周时，以本周一为基准推算显示日期和课前提醒。
  /// 原始开学日期保持不变，关闭手动调整后立即恢复。
  DateTime scheduleStart(DateTime today) {
    if (currentWeekOverride == null) return startDate;
    return DateTime(today.year, today.month,
        today.day - today.weekday + 1 - (weekOn(today) - 1) * 7);
  }

  Semester copyWith({
    String? id,
    String? name,
    DateTime? startDate,
    int? totalWeeks,
    Object? currentWeekOverride = _sentinel,
  }) =>
      Semester(
        id: id ?? this.id,
        name: name ?? this.name,
        startDate: startDate ?? this.startDate,
        totalWeeks: totalWeeks ?? this.totalWeeks,
        currentWeekOverride: identical(currentWeekOverride, _sentinel)
            ? this.currentWeekOverride
            : currentWeekOverride as int?,
      );

  static const _sentinel = Object();
}
