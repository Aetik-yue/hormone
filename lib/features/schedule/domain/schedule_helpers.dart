import 'package:hormone/core/models/course.dart';
import 'package:hormone/core/utils/week_calculator.dart';
import 'package:hormone/features/settings/application/section_times_provider.dart';

/// 今日某一门课的状态（相对当前时刻）。
enum CourseStatus {
  /// 尚未开始
  upcoming,

  /// 正在上课
  ongoing,

  /// 已结束
  done,
}

/// 「今日课程」时间线上的一个条目。
class TodayCourseSlot {
  final Course course;
  final CourseStatus status;

  const TodayCourseSlot({required this.course, required this.status});
}

/// 计算「今日」的课程时间线（纯函数，可单测）。
///
/// 只保留当天星期 × 上课周次命中 [currentWeek] 的课程，按起始节次排序，
/// 并依据当前钟点标注 未开始/进行中/已结束。钟点优先取课程自带
/// startTime/endTime（WebView 导入已补全），缺省回退节次时间表。
List<TodayCourseSlot> todayCourseSlots({
  required List<Course> courses,
  required int currentWeek,
  required DateTime now,
  required Map<int, SectionTime> sectionTimes,
}) {
  final today = now.weekday;
  final slots = courses
      .where((c) =>
          c.dayOfWeek == today && courseOnWeek(c.weeks, currentWeek))
      .toList()
    ..sort((a, b) => a.startSection.compareTo(b.startSection));

  final nowMin = now.hour * 60 + now.minute;
  return slots
      .map((c) {
        final start = _clockToMinutes(
          c.startTime ?? sectionTimes[c.startSection]?.startTime,
        );
        final end = _clockToMinutes(
          c.endTime ?? sectionTimes[c.endSection]?.endTime,
        );
        var status = CourseStatus.upcoming;
        if (start != null && end != null) {
          if (nowMin >= end) {
            status = CourseStatus.done;
          } else if (nowMin >= start) {
            status = CourseStatus.ongoing;
          }
        }
        return TodayCourseSlot(course: c, status: status);
      })
      .toList(growable: false);
}

/// 在激活学期课程中按名称/教师/教室模糊过滤（小写不区分大小写）。
List<Course> filterCourses(List<Course> courses, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return List.of(courses);
  return courses
      .where((c) =>
          c.name.toLowerCase().contains(q) ||
          (c.teacher ?? '').toLowerCase().contains(q) ||
          (c.location ?? '').toLowerCase().contains(q))
      .toList(growable: false);
}

int? _clockToMinutes(String? clock) {
  if (clock == null || clock.isEmpty) return null;
  final parts = clock.split(':');
  if (parts.length != 2) return null;
  final h = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
    return null;
  }
  return h * 60 + m;
}

/// 单日列中一门课的水平排布结果：处理同时段冲突课程并排展示。
class DayCoursePlacement {
  final Course course;
  final int columnIndex;
  final int columnCount;

  const DayCoursePlacement({
    required this.course,
    required this.columnIndex,
    required this.columnCount,
  });
}

/// 为同一天的课程分配非重叠列位：无冲突课程占满整列（columnCount=1），
/// 节次重叠的课程自动并排分列，避免后绘制的课程彻底遮挡先绘制的课程。
List<DayCoursePlacement> layoutDayCourses(List<Course> courses) {
  if (courses.isEmpty) return const [];
  if (courses.length == 1) {
    return [
      DayCoursePlacement(
        course: courses.first,
        columnIndex: 0,
        columnCount: 1,
      ),
    ];
  }

  final sorted = List<Course>.of(courses)
    ..sort((a, b) {
      final byStart = a.startSection.compareTo(b.startSection);
      if (byStart != 0) return byStart;
      final bySpan = b.endSection.compareTo(a.endSection);
      if (bySpan != 0) return bySpan;
      return a.id.compareTo(b.id);
    });

  final placements = <DayCoursePlacement>[];
  var clusterStart = 0;

  while (clusterStart < sorted.length) {
    var clusterEnd = clusterStart;
    var maxEndSection = sorted[clusterStart].endSection;
    while (clusterEnd + 1 < sorted.length &&
        sorted[clusterEnd + 1].startSection <= maxEndSection) {
      clusterEnd++;
      if (sorted[clusterEnd].endSection > maxEndSection) {
        maxEndSection = sorted[clusterEnd].endSection;
      }
    }

    // 贪心分配簇内子列：优先复用已结束的列。
    final columnEnds = <int>[];
    final assigned = <(Course, int)>[];
    for (var i = clusterStart; i <= clusterEnd; i++) {
      final course = sorted[i];
      var col = -1;
      for (var c = 0; c < columnEnds.length; c++) {
        if (columnEnds[c] < course.startSection) {
          col = c;
          columnEnds[c] = course.endSection;
          break;
        }
      }
      if (col == -1) {
        col = columnEnds.length;
        columnEnds.add(course.endSection);
      }
      assigned.add((course, col));
    }

    final totalCols = columnEnds.length;
    for (final (course, col) in assigned) {
      placements.add(
        DayCoursePlacement(
          course: course,
          columnIndex: col,
          columnCount: totalCols,
        ),
      );
    }
    clusterStart = clusterEnd + 1;
  }

  return placements;
}

/// 根据节次时间表自动识别午休、晚休等大时段分界线（返回分界前的节次编号）。
/// 例如第 4 节 11:40 结束、第 5 节 14:00 开始，间隔 >= 45 分钟，返回包含 4。
Set<int> findPeriodBreakSections(
  Map<int, SectionTime> sectionTimes, {
  int minGapMinutes = 45,
}) {
  final breaks = <int>{};
  final maxSection = sectionTimes.length;
  for (var s = 1; s < maxSection; s++) {
    final current = sectionTimes[s];
    final next = sectionTimes[s + 1];
    if (current == null || next == null) continue;
    final currentStart = _clockToMinutes(current.startTime);
    final nextStart = _clockToMinutes(next.startTime);
    if (currentStart == null || nextStart == null) continue;
    final currentEnd = currentStart + current.durationMinutes;
    final gap = nextStart - currentEnd;
    if (gap >= minGapMinutes) {
      breaks.add(s);
    }
  }
  return breaks;
}

/// 计算当前时刻在周视图网格中的纵向像素位置（用于绘制“此时此刻”实时时间线）。
/// 若当前时间早于首节开始或晚于末节结束，或节次未配置时间，返回 null。
double? computeCurrentTimeOffset({
  required DateTime now,
  required Map<int, SectionTime> sectionTimes,
  required double sectionHeight,
  required int totalSections,
}) {
  final timed = <({int section, int start, int end})>[];
  for (var s = 1; s <= totalSections; s++) {
    final info = sectionTimes[s];
    if (info == null) continue;
    final start = _clockToMinutes(info.startTime);
    if (start == null || info.durationMinutes <= 0) continue;
    final end = start + info.durationMinutes;
    timed.add((section: s, start: start, end: end));
  }
  if (timed.isEmpty) return null;

  final nowMin = now.hour * 60 + now.minute;
  if (nowMin < timed.first.start || nowMin > timed.last.end) return null;

  for (var i = 0; i < timed.length; i++) {
    final slot = timed[i];
    if (nowMin >= slot.start && nowMin <= slot.end) {
      final ratio = (nowMin - slot.start) / (slot.end - slot.start);
      return (slot.section - 1 + ratio) * sectionHeight;
    }
    if (i + 1 < timed.length) {
      final next = timed[i + 1];
      if (nowMin > slot.end && nowMin < next.start) {
        final gapRatio = (nowMin - slot.end) / (next.start - slot.end);
        // 紧邻两节在网格上直接衔接，课间停留在两节交界处；若中间隔了无时间节则平滑插值。
        final startY = slot.section * sectionHeight;
        final endY = (next.section - 1) * sectionHeight;
        return startY + (endY - startY) * gapRatio;
      }
    }
  }
  return null;
}

/// 判断一门课程此刻是否正在上课。
bool isCourseOngoingNow({
  required Course course,
  required DateTime now,
  required Map<int, SectionTime> sectionTimes,
}) {
  final start = _clockToMinutes(
    course.startTime ?? sectionTimes[course.startSection]?.startTime,
  );
  final end = _clockToMinutes(
    course.endTime ?? sectionTimes[course.endSection]?.endTime,
  );
  if (start == null || end == null) return false;
  final nowMin = now.hour * 60 + now.minute;
  return nowMin >= start && nowMin < end;
}

/// 从课程的上课周次中挑选最适合跳转的一周：优先选不早于 [currentWeek] 的最近周。
int? pickTargetWeekForCourse(List<int> weeks, {int? currentWeek}) {
  if (weeks.isEmpty) return null;
  final sorted = List<int>.of(weeks)..sort();
  if (currentWeek != null) {
    for (final w in sorted) {
      if (w >= currentWeek) return w;
    }
  }
  return sorted.first;
}