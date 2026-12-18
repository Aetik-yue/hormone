import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:hormone/core/models/semester.dart';
import 'package:hormone/data/providers/database_providers.dart';
import 'package:hormone/data/repositories/course_repository.dart';
import 'package:hormone/data/repositories/semester_repository.dart';

/// 学期编辑表单状态机。新增时 id 为空，保存时生成。
final semesterFormProvider =
    StateNotifierProvider.autoDispose<SemesterFormNotifier, Semester>(
  (ref) => SemesterFormNotifier(
    ref.watch(semesterRepositoryProvider),
    ref.watch(courseRepositoryProvider),
  ),
);

class SemesterFormNotifier extends StateNotifier<Semester> {
  final SemesterRepository _repo;
  final CourseRepository _courseRepo;
  SemesterFormNotifier(this._repo, this._courseRepo)
      : super(Semester(
          id: '',
          name: '',
          startDate: DateTime.now(),
          totalWeeks: 18,
        ));

  bool _initialized = false;

  void init(Semester initial) {
    if (_initialized) return;
    _initialized = true;
    state = initial;
  }

  void setName(String v) => state = state.copyWith(name: v);

  void setStartDate(DateTime d) => state = state.copyWith(startDate: d);

  void setTotalWeeks(int w) {
    final total = w.clamp(1, 30);
    state = state.copyWith(
      totalWeeks: total,
      currentWeekOverride: state.currentWeekOverride?.clamp(1, total),
    );
  }

  void setCurrentWeekOverride(int? w) =>
      state = state.copyWith(currentWeekOverride: w);

  /// 返回保存后的 id。新增时生成 id；[activate] 为 true 则设为唯一激活学期。
  Future<String> save({bool activate = false}) async {
    var s = state;
    if (s.id.isEmpty) s = s.copyWith(id: const Uuid().v4());
    state = s;
    await _repo.upsert(s);
    if (activate) await _repo.setActive(s.id);
    return s.id;
  }

  Future<void> delete() async {
    if (state.id.isEmpty) return;
    // 先清理关联课程，避免孤儿数据
    await _courseRepo.deleteBySemester(state.id);
    await _repo.delete(state.id);
  }
}
