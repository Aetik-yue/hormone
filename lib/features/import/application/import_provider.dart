import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:hormone/core/models/semester.dart';
import 'package:hormone/features/settings/application/section_times_provider.dart';
import 'package:hormone/data/providers/database_providers.dart';
import 'package:hormone/features/import/domain/import_course.dart';
import 'package:hormone/features/import/data/ics_parser.dart';
import 'package:hormone/features/import/data/json_importer.dart';

/// 导入流程状态机。
enum ImportStatus {
  idle, // 尚未选择文件
  picking, // 系统文件选择器拉起中
  parsing, // 解析文件中
  preview, // 解析完成，等待用户勾选与确认
  importing, // 写入数据库
  done, // 导入完成
  error, // 失败（含错误信息）
}

/// 导入页的不可变状态。
class ImportState {
  final ImportStatus status;
  final List<ImportCourse> courses;
  final String? errorMessage;
  final int importedCount;
  final List<String> skipped;
  final int totalWeeks;
  final ImportMode mode;

  const ImportState({
    this.status = ImportStatus.idle,
    this.courses = const [],
    this.errorMessage,
    this.importedCount = 0,
    this.skipped = const [],
    this.totalWeeks = 18,
    this.mode = ImportMode.replace,
  });

  ImportState copyWith({
    ImportStatus? status,
    List<ImportCourse>? courses,
    String? errorMessage,
    int? importedCount,
    List<String>? skipped,
    int? totalWeeks,
    ImportMode? mode,
  }) =>
      ImportState(
        status: status ?? this.status,
        courses: courses ?? this.courses,
        errorMessage: errorMessage ?? this.errorMessage,
        importedCount: importedCount ?? this.importedCount,
        skipped: skipped ?? this.skipped,
        totalWeeks: totalWeeks ?? this.totalWeeks,
        mode: mode ?? this.mode,
      );

  int get selectedCount => courses.where((c) => c.selected).length;
}

final importProvider =
    StateNotifierProvider.autoDispose<ImportNotifier, ImportState>((ref) {
  return ImportNotifier(ref);
});

class ImportNotifier extends StateNotifier<ImportState> {
  final Ref _ref;

  ImportNotifier(this._ref) : super(const ImportState());

  /// 拉起文件选择器 → 读取内容 → 按扩展名分派解析 → 进入预览。
  Future<void> pickAndParse() async {
    // 防止重入：已在进行中时忽略后续调用。
    if (state.status != ImportStatus.idle &&
        state.status != ImportStatus.error &&
        state.status != ImportStatus.done) {
      return;
    }
    state = state.copyWith(status: ImportStatus.picking, errorMessage: null);
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['ics', 'json'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) {
        // 用户取消，回到空闲。
        state = state.copyWith(status: ImportStatus.idle);
        return;
      }
      final file = result.files.single;
      final ext = (file.extension ?? '').toLowerCase();
      final content = _readContent(file);

      state = state.copyWith(status: ImportStatus.parsing);
      final semester = await _activeSemester();
      if (semester == null) {
        state = state.copyWith(
          status: ImportStatus.error,
          errorMessage: '未找到激活学期，请先到「学期」中创建。',
        );
        return;
      }

      final (courses, skipped) = _parseByType(ext, content, semester);
      if (courses.isEmpty) {
        state = state.copyWith(
          status: ImportStatus.error,
          errorMessage: '未能从文件中解析出任何课程，请检查格式。',
          skipped: skipped,
        );
        return;
      }
      state = state.copyWith(
        status: ImportStatus.preview,
        courses: courses,
        totalWeeks: semester.totalWeeks,
        skipped: skipped,
      );
    } catch (e) {
      state = state.copyWith(
        status: ImportStatus.error,
        errorMessage: '解析失败：${e.toString()}',
      );
    }
  }

  void toggleSelected(int index) {
    if (index < 0 || index >= state.courses.length) return;
    final list = [...state.courses];
    list[index] = list[index]._copyWithSelected(!list[index].selected);
    state = state.copyWith(courses: list);
  }

  void setAllSelected(bool selected) {
    state = state.copyWith(
      courses: state.courses.map((c) => c._copyWithSelected(selected)).toList(),
    );
  }

  /// 用勾选的课程替换当前学期课表（每条生成新 id）。
  void setMode(ImportMode mode) => state = state.copyWith(mode: mode);

  Future<void> confirmImport() async {
    final toImport = state.courses.where((c) => c.selected).toList();
    if (toImport.isEmpty) return;

    final semester = await _activeSemester();
    if (semester == null) return;
    final repo = _ref.read(courseRepositoryProvider);

    state = state.copyWith(status: ImportStatus.importing);
    try {
      final uuid = const Uuid();
      final replacements = toImport
          .map((course) => course.toCourse(semester.id).copyWith(id: uuid.v4()))
          .toList(growable: false);

      // 合并：保留现有课程；替换：整体覆盖，都不影响其他学期课程。
      if (state.mode == ImportMode.merge) {
        await repo.addCourses(semester.id, replacements);
      } else {
        await repo.replaceForSemester(semester.id, replacements);
      }
      final count = replacements.length;

      // 课程流由 drift watch 自动发射新数据，无需手动 invalidate；
      // 桌面小组件刷新由根部的 _AppEffects 集中监听，这里不再单独触发。

      if (!mounted) return;
      state = state.copyWith(
        status: ImportStatus.done,
        importedCount: count,
        courses: const [],
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        status: ImportStatus.error,
        errorMessage: '写入课表失败：$e',
      );
    }
  }

  void reset() => state = const ImportState();

  // ---- 内部工具 ----

  Future<Semester?> _activeSemester() async {
    final repo = _ref.read(semesterRepositoryProvider);
    return repo.getActiveSemester();
  }

  (List<ImportCourse>, List<String>) _parseByType(
    String ext,
    String content,
    Semester semester,
  ) {
    switch (ext) {
      case 'json':
        final result = JsonCourseImporter.parse(
          content,
          totalWeeks: semester.totalWeeks,
        );
        return (result.courses, result.skipped);
      case 'ics':
        return (
          IcsCourseParser.parse(
            content,
            semesterStart: semester.startDate,
            sectionStarts: _ref.read(sectionTimesProvider)
                .map((key, time) => MapEntry(key, time.startTime)),
            totalWeeks: semester.totalWeeks,
          ),
          const <String>[],
        );
      default:
        // 不支持的格式，返回空。
        return (const <ImportCourse>[], const <String>[]);
    }
  }

  String _readContent(PlatformFile file) {
    if (file.bytes != null) {
      return utf8.decode(file.bytes as Uint8List, allowMalformed: true);
    }
    // withData:true 应始终提供字节；缺失视为错误。
    throw Exception('无法读取文件内容，请重试。');
  }
}

/// [ImportCourse] 的私有便捷复制（仅翻转 selected），避免对外暴露可变字段。
extension _ImportCourseCopy on ImportCourse {
  ImportCourse _copyWithSelected(bool selected) => ImportCourse(
        name: name,
        teacher: teacher,
        location: location,
        dayOfWeek: dayOfWeek,
        startSection: startSection,
        endSection: endSection,
        startTime: startTime,
        endTime: endTime,
        weeks: weeks,
        colorValue: colorValue,
        notes: notes,
        source: source,
        selected: selected,
      );
}
