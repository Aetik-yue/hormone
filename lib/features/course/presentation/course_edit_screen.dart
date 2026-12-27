import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:hormone/core/constants/app_constants.dart';
import 'package:hormone/core/models/course.dart';
import 'package:hormone/core/motion/app_motion.dart';
import 'package:hormone/core/theme/app_theme.dart';
import 'package:hormone/data/providers/database_providers.dart';
import 'package:hormone/features/course/application/course_form_provider.dart';
import 'package:hormone/features/schedule/presentation/week_view.dart';
import 'package:hormone/features/semester/application/semester_providers.dart';
import 'package:hormone/features/settings/application/section_times_provider.dart';

const List<String> _weekdayShortLabels = ['一', '二', '三', '四', '五', '六', '日'];
const List<String> _weekdayLabels = [
  '周一',
  '周二',
  '周三',
  '周四',
  '周五',
  '周六',
  '周日',
];

class CourseEditScreen extends ConsumerStatefulWidget {
  final String? courseId;
  final CourseQuickCreateDraft? quickDraft;

  const CourseEditScreen({
    super.key,
    this.courseId,
    this.quickDraft,
  });

  @override
  ConsumerState<CourseEditScreen> createState() => _CourseEditScreenState();
}

class _CourseEditScreenState extends ConsumerState<CourseEditScreen> {
  bool _initialized = false;
  bool _isDirty = false;
  bool _saving = false;

  void _markDirty() {
    if (!_isDirty) {
      setState(() => _isDirty = true);
    }
  }

  Course _applyDraftIfNeeded(Course base) {
    final draft = widget.quickDraft;
    if (draft == null ||
        (widget.courseId != null && widget.courseId!.isNotEmpty)) {
      return base;
    }
    return base.copyWith(
      dayOfWeek: draft.dayOfWeek.clamp(1, 7),
      startSection: draft.startSection,
      endSection: math.max(draft.startSection, draft.endSection),
    );
  }

  @override
  Widget build(BuildContext context) {
    final initAsync = ref.watch(courseInitialProvider(widget.courseId));
    final isCopy = widget.courseId?.startsWith('copy:') ?? false;
    final isEdit =
        widget.courseId != null && widget.courseId!.isNotEmpty && !isCopy;

    return PopScope(
      canPop: !_isDirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _handleClose(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.close),
            tooltip: '关闭',
            onPressed: () {
              AppHaptics.tap();
              _handleClose(context);
            },
          ),
          title: Text(isEdit ? '编辑课程' : (isCopy ? '复制课程' : '添加课程')),
          centerTitle: false,
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton(
                onPressed: _saving ? null : () => _save(context),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(60, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: _saving
                    ? const SizedBox.square(
                        dimension: 15,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('保存'),
              ),
            ),
          ],
        ),
        body: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          behavior: HitTestBehavior.translucent,
          child: initAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('加载失败：$e')),
            data: (rawInitial) {
              final initial = _applyDraftIfNeeded(rawInitial);
              if (!_initialized) {
                _initialized = true;
                Future.microtask(() {
                  if (mounted) {
                    ref.read(courseFormProvider.notifier).init(initial);
                  }
                });
              }
              return CourseFormBody(
                initial: initial,
                isEdit: isEdit,
                onChanged: _markDirty,
                onDeleted: () {
                  if (mounted) {
                    setState(() => _isDirty = false);
                    context.pop();
                  }
                },
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _handleClose(BuildContext context) async {
    if (!_isDirty) {
      if (context.mounted) context.pop();
      return;
    }
    AppHaptics.warning();
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('放弃修改？'),
        content: const Text('你有未保存的修改，确定要放弃吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('继续编辑'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('放弃'),
          ),
        ],
      ),
    );
    if (discard == true && context.mounted) {
      setState(() => _isDirty = false);
      context.pop();
    }
  }

  Future<void> _save(BuildContext context) async {
    final course = ref.read(courseFormProvider);
    if (course.name.trim().isEmpty) {
      AppHaptics.warning();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请填写课程名称')),
      );
      return;
    }
    setState(() => _saving = true);
    bool? ok;
    try {
      ok = await ref.read(courseFormProvider.notifier).save();
    } catch (e) {
      AppHaptics.warning();
      if (mounted) setState(() => _saving = false);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('保存失败：$e')),
        );
      }
      return;
    }
    if (mounted) setState(() => _saving = false);
    if (ok == null) {
      AppHaptics.warning();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('请至少选择一周，否则课程不会显示')),
        );
      }
      return;
    }
    if (!ok) {
      AppHaptics.warning();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('请先在「学期管理」中创建学期')),
        );
      }
      return;
    }
    AppHaptics.confirm();
    if (mounted) setState(() => _isDirty = false);
    if (context.mounted) context.pop();
  }
}

class CourseFormBody extends ConsumerStatefulWidget {
  final Course initial;
  final bool isEdit;
  final VoidCallback? onChanged;
  final VoidCallback? onDeleted;
  const CourseFormBody({
    super.key,
    required this.initial,
    required this.isEdit,
    this.onChanged,
    this.onDeleted,
  });

  @override
  ConsumerState<CourseFormBody> createState() => _CourseFormBodyState();
}

class _CourseFormBodyState extends ConsumerState<CourseFormBody> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _teacherCtrl;
  late final TextEditingController _locationCtrl;
  late final TextEditingController _notesCtrl;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initial.name);
    _teacherCtrl = TextEditingController(text: widget.initial.teacher ?? '');
    _locationCtrl = TextEditingController(text: widget.initial.location ?? '');
    _notesCtrl = TextEditingController(text: widget.initial.notes ?? '');

    _nameCtrl.addListener(() {
      ref.read(courseFormProvider.notifier).setName(_nameCtrl.text);
      widget.onChanged?.call();
    });
    _teacherCtrl.addListener(() {
      ref.read(courseFormProvider.notifier).setTeacher(_teacherCtrl.text);
      widget.onChanged?.call();
    });
    _locationCtrl.addListener(() {
      ref.read(courseFormProvider.notifier).setLocation(_locationCtrl.text);
      widget.onChanged?.call();
    });
    _notesCtrl.addListener(() {
      ref.read(courseFormProvider.notifier).setNotes(_notesCtrl.text);
      widget.onChanged?.call();
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _teacherCtrl.dispose();
    _locationCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final formCourse = ref.watch(courseFormProvider);
    final course =
        formCourse.semesterId.isEmpty && widget.initial.semesterId.isNotEmpty
            ? widget.initial
            : formCourse;
    final semester = ref.watch(activeSemesterProvider);
    final totalWeeks = semester.whenOrNull(data: (s) => s?.totalWeeks) ?? 18;
    final sectionTimes = ref.watch(sectionTimesProvider);
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);

    final previewCourse = course.copyWith(
      name: course.name.trim().isEmpty ? '课程名称预览' : course.name.trim(),
      location: (course.location?.trim().isEmpty ?? true)
          ? '上课教室'
          : course.location!.trim(),
    );
    final startClock = sectionTimes[course.startSection]?.startTime ?? '';
    final endClock = sectionTimes[course.endSection]?.endTime ?? '';
    final clockRange = startClock.isNotEmpty && endClock.isNotEmpty
        ? '$startClock - $endClock'
        : null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
      children: [
        // ── 素纸实时卡片预览 ──
        _FormSectionCard(
          child: Row(
            children: [
              SizedBox(
                width: 68,
                height: 84,
                child: IgnorePointer(
                  child: CourseCard(
                    course: previewCourse,
                    onTap: _noop,
                    onLongPress: _noop,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      course.name.trim().isEmpty ? '未命名课程' : course.name.trim(),
                      style: theme.textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${_weekdayLabels[course.dayOfWeek - 1]} · 第${course.startSection}-${course.endSection}节'
                      '${clockRange != null ? ' ($clockRange)' : ''}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface,
                        fontFeatures: kTabularFigures,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '已选 ${course.weeks.length} 周'
                      '${(course.location?.trim().isNotEmpty ?? false) ? ' · ${course.location!.trim()}' : ''}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFeatures: kTabularFigures,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // ── 基本信息 ──
        _FormSectionCard(
          title: '基本信息',
          child: Column(
            children: [
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: '课程名称',
                  hintText: '如：高等数学',
                ),
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _locationCtrl,
                decoration: const InputDecoration(
                  labelText: '教室',
                  hintText: '选填，如：教三-201',
                ),
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _teacherCtrl,
                decoration: const InputDecoration(
                  labelText: '教师',
                  hintText: '选填',
                ),
                textInputAction: TextInputAction.next,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // ── 时间安排（素雅滑块分段星期条） ──
        _FormSectionCard(
          title: '时间安排',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SlidingWeekdayBar(
                selectedDay: course.dayOfWeek,
                onSelected: (day) {
                  AppHaptics.tap();
                  ref.read(courseFormProvider.notifier).setDayOfWeek(day);
                  widget.onChanged?.call();
                },
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _SectionDropdown(
                      label: '起始节次',
                      value: course.startSection,
                      sectionTimes: sectionTimes,
                      onChanged: (v) {
                        if (v == null) return;
                        AppHaptics.tap();
                        ref
                            .read(courseFormProvider.notifier)
                            .setStartSection(v);
                        widget.onChanged?.call();
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _SectionDropdown(
                      label: '结束节次',
                      value: course.endSection,
                      sectionTimes: sectionTimes,
                      onChanged: (v) {
                        if (v == null) return;
                        AppHaptics.tap();
                        ref.read(courseFormProvider.notifier).setEndSection(v);
                        widget.onChanged?.call();
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // ── 上课周次 ──
        _FormSectionCard(
          title: '上课周次',
          trailing: Text(
            '已选 ${course.weeks.length} 周',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontFeatures: kTabularFigures,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _QuickWeekPill(
                    label: '全选',
                    onTap: () {
                      AppHaptics.tap();
                      ref.read(courseFormProvider.notifier).setAllWeeks(
                            List.generate(totalWeeks, (i) => i + 1),
                          );
                      widget.onChanged?.call();
                    },
                  ),
                  _QuickWeekPill(
                    label: '单周',
                    onTap: () {
                      AppHaptics.tap();
                      ref
                          .read(courseFormProvider.notifier)
                          .setOddWeeks(totalWeeks);
                      widget.onChanged?.call();
                    },
                  ),
                  _QuickWeekPill(
                    label: '双周',
                    onTap: () {
                      AppHaptics.tap();
                      ref
                          .read(courseFormProvider.notifier)
                          .setEvenWeeks(totalWeeks);
                      widget.onChanged?.call();
                    },
                  ),
                  _QuickWeekPill(
                    label: '反选',
                    onTap: () {
                      AppHaptics.tap();
                      ref
                          .read(courseFormProvider.notifier)
                          .invertWeeks(totalWeeks);
                      widget.onChanged?.call();
                    },
                  ),
                  _QuickWeekPill(
                    label: '清空',
                    onTap: () {
                      AppHaptics.tap();
                      ref.read(courseFormProvider.notifier).clearWeeks();
                      widget.onChanged?.call();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 6,
                  mainAxisSpacing: 7,
                  crossAxisSpacing: 7,
                  childAspectRatio: 1.25,
                ),
                itemCount: totalWeeks,
                itemBuilder: (context, i) {
                  final w = i + 1;
                  final selected = course.weeks.contains(w);
                  return Material(
                    color: selected
                        ? theme.colorScheme.primary
                        : palette.surfaceSubtle,
                    borderRadius: BorderRadius.circular(8),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () {
                        AppHaptics.tap();
                        ref.read(courseFormProvider.notifier).toggleWeek(
                              w,
                              maxWeek: math.max(40, totalWeeks),
                            );
                        widget.onChanged?.call();
                      },
                      child: Center(
                        child: Text(
                          '$w',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontFeatures: kTabularFigures,
                            color: selected
                                ? theme.colorScheme.onPrimary
                                : theme.colorScheme.onSurface,
                            fontWeight:
                                selected ? FontWeight.w600 : FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // ── 卡片配色（低饱和莫兰迪矿物色盘 + 素雅外环） ──
        _FormSectionCard(
          title: '卡片颜色',
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            children: AppConstants.coursePalette.map((c) {
              final selected = course.colorValue == c;
              final swatch = harmonizeCourseAccent(
                Color(c),
                theme.brightness,
              );
              return GestureDetector(
                onTap: () {
                  AppHaptics.tap();
                  ref.read(courseFormProvider.notifier).setColor(c);
                  widget.onChanged?.call();
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 34,
                  height: 34,
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected
                          ? theme.colorScheme.primary
                          : Colors.transparent,
                      width: 1.6,
                    ),
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: swatch,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 12),

        // ── 备注 ──
        _FormSectionCard(
          title: '备注',
          child: TextField(
            controller: _notesCtrl,
            decoration: const InputDecoration(
              hintText: '选填，如：实验课需自带电脑、教材版本等',
            ),
            maxLines: 3,
          ),
        ),

        if (widget.isEdit) ...[
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => _delete(context),
            style: OutlinedButton.styleFrom(
              foregroundColor: theme.colorScheme.error,
              side: BorderSide(
                color: theme.colorScheme.error.withAlpha(110),
              ),
            ),
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label: const Text('删除课程'),
          ),
        ],
      ],
    );
  }

  Future<void> _delete(BuildContext context) async {
    final id = widget.initial.id;
    if (id.isEmpty) return;
    AppHaptics.warning();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除课程'),
        content: const Text('确定要删除这门课程吗？此操作不可撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(ctx).colorScheme.error,
            ),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await ref.read(courseRepositoryProvider).delete(id);
      } catch (e) {
        AppHaptics.warning();
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('删除失败：$e')),
          );
        }
        return;
      }
      AppHaptics.confirm();
      if (widget.onDeleted != null) {
        widget.onDeleted!();
      } else if (context.mounted) {
        context.pop();
      }
    }
  }
}

/// 素雅凹槽滑动分段星期条（纯平纸面滑块，无渐变光晕）。
class _SlidingWeekdayBar extends StatelessWidget {
  final int selectedDay;
  final ValueChanged<int> onSelected;

  const _SlidingWeekdayBar({
    required this.selectedDay,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);
    final alignX = -1.0 + ((selectedDay - 1) / 6.0) * 2.0;

    return Container(
      height: 38,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: palette.surfaceSubtle,
        borderRadius: BorderRadius.circular(10),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final itemWidth = constraints.maxWidth / 7;
          return Stack(
            children: [
              AnimatedAlign(
                duration: const Duration(milliseconds: 190),
                curve: Curves.easeOutCubic,
                alignment: Alignment(alignX, 0),
                child: Container(
                  width: itemWidth,
                  height: double.infinity,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(7.5),
                    border: Border.all(
                      color: palette.cardBorder,
                      width: 0.75,
                    ),
                  ),
                ),
              ),
              Row(
                children: List.generate(7, (i) {
                  final day = i + 1;
                  final selected = day == selectedDay;
                  return Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(7.5),
                      onTap: () => onSelected(day),
                      child: Center(
                        child: Text(
                          _weekdayShortLabels[i],
                          semanticsLabel: _weekdayLabels[i],
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: selected
                                ? theme.colorScheme.onSurface
                                : theme.colorScheme.onSurfaceVariant,
                            fontWeight:
                                selected ? FontWeight.w600 : FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],
          );
        },
      ),
    );
  }
}

void _noop() {}

class _FormSectionCard extends StatelessWidget {
  final String? title;
  final Widget? trailing;
  final Widget child;

  const _FormSectionCard({
    this.title,
    this.trailing,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null) ...[
              Row(
                children: [
                  Text(
                    title!,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  if (trailing != null) trailing!,
                ],
              ),
              const SizedBox(height: 12),
            ],
            child,
          ],
        ),
      ),
    );
  }
}

class _QuickWeekPill extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _QuickWeekPill({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);
    return Material(
      color: palette.surfaceSubtle,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: BorderSide(color: palette.cardBorder, width: 0.75),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          child: Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurface,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionDropdown extends StatelessWidget {
  final String label;
  final int value;
  final Map<int, SectionTime> sectionTimes;
  final void Function(int?) onChanged;

  const _SectionDropdown({
    required this.label,
    required this.value,
    required this.sectionTimes,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final maxSections = math.max(sectionTimes.length, value);
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: value > 0 && value <= maxSections ? value : null,
          isExpanded: true,
          items: List.generate(maxSections, (i) {
            final s = i + 1;
            final sectionTime = sectionTimes[s];
            final display =
                sectionTime != null && sectionTime.startTime.isNotEmpty
                    ? '第$s节 · ${sectionTime.timeRange}'
                    : '第$s节';
            return DropdownMenuItem(
              value: s,
              child: Text(
                display,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontFeatures: kTabularFigures),
              ),
            );
          }),
          onChanged: onChanged,
        ),
      ),
    );
  }
}
