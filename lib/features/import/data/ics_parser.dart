import 'package:hormone/core/constants/app_constants.dart';
import 'package:hormone/core/utils/week_calculator.dart';
import 'package:hormone/features/import/domain/import_course.dart';

/// 自包含的 ICS（iCalendar）课程解析器。
///
/// 仅依赖标准库，避免外部包 API 形状变化带来的风险。覆盖课程表场景常见的
/// `VEVENT` + `RRULE:FREQ=WEEKLY`（含 `BYDAY` / `INTERVAL` / `COUNT` / `UNTIL`）。
///
/// 时区说明（MVP 简化）：忽略 `TZID`，将时间按学校本地时间处理；UTC（`Z` 后缀）
/// 转换为设备本地时间。
class IcsCourseParser {
  static const _weekdayMap = {
    'MO': 1,
    'TU': 2,
    'WE': 3,
    'TH': 4,
    'FR': 5,
    'SA': 6,
    'SU': 7,
  };

  /// 解析整段 ICS 文本为导入课程列表。
  ///
  /// [semesterStart] 与 [totalWeeks] 用于把重复事件的真实日期映射到「教学周」。
  static List<ImportCourse> parse(
    String ics, {
    required DateTime semesterStart,
    required int totalWeeks,
    Map<int, String> sectionStarts = AppConstants.sectionStartTimes,
  }) {
    final blocks = _extractVevents(_unfold(ics));
    final result = <ImportCourse>[];

    for (final ev in blocks) {
      if (ev['STATUS']?.toUpperCase() == 'CANCELLED') continue;
      final summary = _decode(ev['SUMMARY'] ?? '未命名课程');
      final location = _decode(ev['LOCATION']);
      final description = _decode(ev['DESCRIPTION']);
      final dtstart = ev['DTSTART'];
      if (dtstart == null) continue;

      final start = _parseDateTime(dtstart);
      if (start == null) continue;
      final end = ev['DTEND'] != null ? _parseDateTime(ev['DTEND']!) : null;

      if (end != null &&
          (!end.isAfter(start) ||
              end.day != start.day ||
              end.month != start.month ||
              end.year != start.year))
        continue;
      final firstWeek = computeCurrentWeek(semesterStart, start);
      if (firstWeek < 1 || firstWeek > totalWeeks) continue;
      final occurrences = _occurrences(
        start,
        firstWeek,
        totalWeeks,
        ev['RRULE']?.toUpperCase(),
        ev['EXDATE'],
      );
      final startSection = _section(start, sectionStarts);
      final endSection =
          end == null ? startSection : _section(end, sectionStarts, end: true);
      if (endSection < startSection) continue;
      final color = _pickColor(result.length);
      for (final entry in occurrences.entries) {
        result.add(
          ImportCourse(
            name: summary,
            teacher: _extractTeacher(description),
            location: location,
            dayOfWeek: entry.key,
            startSection: startSection,
            endSection: endSection,
            startTime: _hhmm(start),
            endTime: end != null ? _hhmm(end) : null,
            weeks: entry.value,
            colorValue: color,
            notes: _stripTeacher(description),
            source: 'ics',
          ),
        );
      }
    }
    return result;
  }

  // DTEND 为开区间，恰好在下一节开始时结束的课不占用下一节。
  static int _section(
    DateTime time,
    Map<int, String> starts, {
    bool end = false,
  }) {
    final clock = _hhmm(time);
    var best = 1;
    for (final entry in starts.entries) {
      if (entry.value.isEmpty) continue;
      final cmp = entry.value.compareTo(clock);
      if (cmp < 0 || (cmp == 0 && (!end || time.second > 0))) {
        if (entry.key > best) best = entry.key;
      }
    }
    return best;
  }

  /// 按日期展开，再按星期聚合。COUNT 统计整个序列，排除日期不补课。
  static Map<int, List<int>> _occurrences(
    DateTime start,
    int firstWeek,
    int totalWeeks,
    String? rule,
    String? exclusions,
  ) {
    final weekly = rule != null && rule.split(';').contains('FREQ=WEEKLY');
    final interval = (_parseInterval(rule) ?? 1).clamp(1, 52);
    final days = weekly ? _parseByDays(rule).toSet().toList() : <int>[];
    if (days.isEmpty) days.add(start.weekday);
    days.sort();
    final count = weekly ? _parseCount(rule) : 1;
    final until = _parseUntil(rule);
    final excluded =
        (exclusions ?? '')
            .split(',')
            .map(_parseDateTime)
            .whereType<DateTime>()
            .map((d) => (d.year, d.month, d.day))
            .toSet();
    final result = <int, List<int>>{};
    var seen = 0;
    for (var week = firstWeek; week <= totalWeeks; week += interval) {
      for (final day in days) {
        final date = DateTime(
          start.year,
          start.month,
          start.day + (week - firstWeek) * 7 + day - start.weekday,
          start.hour,
          start.minute,
          start.second,
        );
        if (date.isBefore(start)) continue;
        if ((count != null && seen >= count) ||
            (until != null && date.isAfter(until)))
          return result;
        seen++;
        if (excluded.contains((date.year, date.month, date.day))) continue;
        (result[day] ??= []).add(week);
      }
    }
    return result;
  }

  // ---- 低层解析工具 ----

  /// 去掉换行续行（RFC5545 行折叠：以空格/制表符开头的行是上一行续接）。
  static List<String> _unfold(String ics) {
    final out = <String>[];
    for (var line in ics.split('\n')) {
      line = line.replaceAll('\r', '');
      if (line.startsWith(' ') || line.startsWith('\t')) {
        if (out.isNotEmpty) out[out.length - 1] += line.substring(1);
      } else {
        out.add(line);
      }
    }
    return out;
  }

  /// 提取所有 VEVENT 块为字段映射（键已去掉参数，如 `DTSTART;TZID=...` → `DTSTART`）。
  static List<Map<String, String>> _extractVevents(List<String> lines) {
    final events = <Map<String, String>>[];
    Map<String, String>? current;
    var nested = 0;
    for (final raw in lines) {
      final line = raw.trim();
      if (current != null && line.startsWith('BEGIN:')) {
        nested++;
        continue;
      }
      if (nested > 0) {
        if (line.startsWith('END:')) nested--;
        continue;
      }
      if (line == 'BEGIN:VEVENT') {
        current = {};
      } else if (line == 'END:VEVENT') {
        if (current != null) events.add(current);
        current = null;
      } else if (current != null && line.contains(':')) {
        final idx = line.indexOf(':');
        final key = line.substring(0, idx).split(';').first.toUpperCase();
        final value = line.substring(idx + 1);
        current[key] =
            key == 'EXDATE' && current.containsKey(key)
                ? '${current[key]},$value'
                : value;
      }
    }
    return events;
  }

  /// 解析 ICS 日期时间：`20240902T080000`、`...Z`（UTC，转为本地时间）、`20240902`。
  static DateTime? _parseDateTime(String s) {
    final v = s.trim();
    if (!RegExp(r'^\d{8}(T\d{4}(\d{2})?Z?)?$').hasMatch(v)) return null;
    final dt = DateTime.tryParse(v);
    if (dt == null ||
        dt.year != int.parse(v.substring(0, 4)) ||
        dt.month != int.parse(v.substring(4, 6)) ||
        dt.day != int.parse(v.substring(6, 8)) ||
        (v.length > 8 &&
            (dt.hour != int.parse(v.substring(9, 11)) ||
                dt.minute != int.parse(v.substring(11, 13)))))
      return null;
    return dt.toLocal();
  }

  static String _hhmm(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  static int? _parseInterval(String? rrule) {
    if (rrule == null) return null;
    return _intParam(rrule, 'INTERVAL');
  }

  static int? _parseCount(String? rrule) {
    if (rrule == null) return null;
    return _intParam(rrule, 'COUNT');
  }

  static DateTime? _parseUntil(String? rrule) {
    if (rrule == null) return null;
    final m = RegExp(r'UNTIL=([0-9TZ]+)').firstMatch(rrule);
    if (m == null) return null;
    final raw = m.group(1)!;
    return _parseDateTime(raw.length == 8 ? '${raw}T235959' : raw);
  }

  static List<int> _parseByDays(String? rrule) {
    if (rrule == null) return const [];
    final m = RegExp(r'BYDAY=([^;]+)').firstMatch(rrule);
    if (m == null) return const [];
    return m
        .group(1)!
        .split(',')
        .map(
          (d) =>
              _weekdayMap[d.trim().toUpperCase().replaceFirst(
                RegExp(r'^[+-]?\d+'),
                '',
              )],
        )
        .where((d) => d != null)
        .cast<int>()
        .toList();
  }

  static int? _intParam(String rrule, String key) {
    final m = RegExp('$key=([0-9]+)').firstMatch(rrule);
    if (m == null) return null;
    return int.tryParse(m.group(1)!);
  }

  /// 处理转义序列（常见 \\n、\\,、\\;）。
  static String _decode(String? s) {
    if (s == null) return '';
    return s
        .replaceAll(r'\n', '\n')
        .replaceAll(r'\N', '\n')
        .replaceAll(r'\,', ',')
        .replaceAll(r'\;', ';');
  }

  /// 从 DESCRIPTION 提取教师（形如 "教师: 张三" / "teacher:张三" / "张三"）。
  static String? _extractTeacher(String? description) {
    if (description == null || description.isEmpty) return null;
    final m = RegExp(
      r'(?:教师|teacher|授课教师)\s*[:：]\s*(.+)',
      caseSensitive: false,
    ).firstMatch(description);
    if (m != null) return m.group(1)?.trim();
    // 退而求其次：取第一句非空文本作为教师。
    final first = description.split(RegExp(r'[\n;；]')).first.trim();
    return first.isEmpty ? null : first;
  }

  static String? _stripTeacher(String? description) {
    if (description == null) return null;
    // 去掉已单独提取的教师片段，保留其余备注。
    return description
        .replaceAll(
          RegExp(r'(?:教师|teacher|授课教师)\s*[:：]\s*\S+', caseSensitive: false),
          '',
        )
        .replaceAll(RegExp(r'[\n\s]+'), ' ')
        .trim();
  }

  static int _pickColor(int index) => AppConstants.courseAutoColor(index);
}
