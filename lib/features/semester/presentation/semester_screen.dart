import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import 'package:hormone/core/models/semester.dart';
import 'package:hormone/core/motion/app_motion.dart';
import 'package:hormone/core/theme/app_theme.dart';
import 'package:hormone/core/utils/week_calculator.dart';
import 'package:hormone/data/providers/database_providers.dart';
import 'package:hormone/features/semester/application/semester_form_provider.dart';
import 'package:hormone/features/semester/application/semester_providers.dart';

class SemesterScreen extends ConsumerWidget {
  const SemesterScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final semestersAsync = ref.watch(semestersProvider);
    final activeAsync = ref.watch(activeSemesterProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('学期管理'),
        centerTitle: false,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
      ),
      body: semestersAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载失败：$e')),
        data: (semesters) {
          final activeId = activeAsync.whenOrNull(data: (s) => s?.id);
          if (semesters.isEmpty) {
            final theme = Theme.of(context);
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Icon(
                      Icons.calendar_month_outlined,
                      size: 30,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text('还没有学期', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text('点击右下角按钮创建第一个学期', style: theme.textTheme.bodySmall),
                ],
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 96),
            itemCount: semesters.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (_, i) {
              final s = semesters[i];
              final isActive = s.id == activeId;
              return StaggeredEntrance(
                index: i,
                stepDelay: const Duration(milliseconds: 40),
                child: _SemesterCard(
                  semester: s,
                  isActive: isActive,
                  onTap: () {
                    AppHaptics.cardPress();
                    _openEdit(context, ref, s);
                  },
                  onActivate: isActive
                      ? null
                      : () async {
                          AppHaptics.confirm();
                          await ref.read(semesterRepositoryProvider).setActive(
                                s.id,
                              );
                          ref.invalidate(activeSemesterProvider);
                          ref.invalidate(semestersProvider);
                        },
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openEdit(context, ref, null),
        tooltip: '添加学期',
        child: const Icon(Icons.add_rounded),
      ),
    );
  }

  void _openEdit(BuildContext context, WidgetRef ref, Semester? initial) {
    showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => SemesterEditSheet(initial: initial),
    ).then((changed) {
      if (changed == true) {
        // 列表与首页（激活学期/当前周）同步刷新。
        ref.invalidate(semestersProvider);
        ref.invalidate(activeSemesterProvider);
        ref.invalidate(semesterFormProvider);
      }
    });
  }
}

class _SemesterCard extends StatelessWidget {
  final Semester semester;
  final bool isActive;
  final VoidCallback onTap;
  final VoidCallback? onActivate;

  const _SemesterCard({
    required this.semester,
    required this.isActive,
    required this.onTap,
    this.onActivate,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);
    final week = semester.weekOn(DateTime.now());
    final weekLabel = week < 1
        ? '未开学'
        : (week > semester.totalWeeks ? '已结束' : '第 $week 周');
    final progress = week < 1
        ? 0.0
        : (week / semester.totalWeeks).clamp(0.0, 1.0).toDouble();
    final end = dateForWeekday(semester.startDate, semester.totalWeeks, 7);
    final range =
        '${DateFormat('yyyy-MM-dd').format(semester.startDate)} ~ ${DateFormat('yyyy-MM-dd').format(end)}';

    return TactileBounce(
      child: Material(
        color: theme.colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: isActive ? theme.colorScheme.primary : palette.cardBorder,
            width: isActive ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              semester.name.isEmpty ? '未命名学期' : semester.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (isActive) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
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
                                '当前',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onPrimary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (onActivate != null)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: TextButton(
                          onPressed: onActivate,
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          child: const Text('设为当前'),
                        ),
                      ),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(
                      Icons.date_range_outlined,
                      size: 14,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      range,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFeatures: kTabularFigures,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: SizedBox(
                          height: 5,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              ColoredBox(color: palette.surfaceSubtle),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: FractionallySizedBox(
                                  widthFactor: progress,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: isActive
                                          ? harmonizedAccentGradient(
                                              theme.colorScheme.primary,
                                              brightness: theme.brightness,
                                              hueShift: 22,
                                            )
                                          : null,
                                      color: isActive
                                          ? null
                                          : theme.colorScheme.secondary,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '共 ${semester.totalWeeks} 周 · $weekLabel',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: isActive
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                        fontFeatures: kTabularFigures,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 学期新增/编辑底部弹层。
class SemesterEditSheet extends ConsumerStatefulWidget {
  final Semester? initial;
  const SemesterEditSheet({super.key, this.initial});

  @override
  ConsumerState<SemesterEditSheet> createState() => _SemesterEditSheetState();
}

class _SemesterEditSheetState extends ConsumerState<SemesterEditSheet> {
  late final TextEditingController _nameCtrl;
  bool _activate = false;
  bool _overrideOn = false;

  @override
  void initState() {
    super.initState();
    final s = widget.initial ??
        Semester(id: '', name: '', startDate: DateTime.now(), totalWeeks: 18);
    _nameCtrl = TextEditingController(text: s.name);
    _overrideOn = s.currentWeekOverride != null;
    // initState 中不可修改 Provider 状态（riverpod 禁止在 Widget 生命周期内修改），
    // 延迟到微任务执行，待当前 build 完成后再初始化表单。
    Future.microtask(() {
      if (mounted) ref.read(semesterFormProvider.notifier).init(s);
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final semester = ref.watch(semesterFormProvider);
    final isEdit = widget.initial != null;
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
          left: 20,
          right: 20,
          top: 4,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isEdit ? '编辑学期' : '新建学期',
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: '学期名称',
                  hintText: '如：2026春学期',
                  prefixIcon: Icon(Icons.school_outlined, size: 20),
                ),
                onChanged: (v) =>
                    ref.read(semesterFormProvider.notifier).setName(v),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: palette.surfaceSubtle.withAlpha(145),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: palette.cardBorder),
                ),
                child: Column(
                  children: [
                    _Row(
                      label: '开学日期',
                      child: TextButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: semester.startDate,
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                          );
                          if (picked != null) {
                            ref
                                .read(semesterFormProvider.notifier)
                                .setStartDate(picked);
                          }
                        },
                        icon: const Icon(Icons.calendar_today_outlined, size: 16),
                        label: Text(
                          DateFormat('yyyy-MM-dd').format(semester.startDate),
                          style: const TextStyle(
                            fontFeatures: kTabularFigures,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    _Row(
                      label: '总周数',
                      child: _Stepper(
                        value: semester.totalWeeks,
                        min: 1,
                        max: 30,
                        onChanged: (v) => ref
                            .read(semesterFormProvider.notifier)
                            .setTotalWeeks(v),
                      ),
                    ),
                    const Divider(height: 1),
                    _Row(
                      label: '手动当前周',
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Switch(
                            value: _overrideOn,
                            onChanged: (v) => setState(() {
                              _overrideOn = v;
                              if (!v) {
                                ref
                                    .read(semesterFormProvider.notifier)
                                    .setCurrentWeekOverride(null);
                              } else {
                                final computedWeek = computeCurrentWeek(
                                  semester.startDate,
                                  DateTime.now(),
                                );
                                final defaultWeek = computedWeek < 1
                                    ? 1
                                    : (computedWeek > semester.totalWeeks
                                        ? semester.totalWeeks
                                        : computedWeek);
                                ref
                                    .read(semesterFormProvider.notifier)
                                    .setCurrentWeekOverride(
                                      semester.currentWeekOverride ??
                                          defaultWeek,
                                    );
                              }
                            }),
                          ),
                          if (_overrideOn)
                            _Stepper(
                              value: semester.currentWeekOverride ??
                                  computeCurrentWeek(
                                    semester.startDate,
                                    DateTime.now(),
                                  ).clamp(1, semester.totalWeeks),
                              min: 1,
                              max: semester.totalWeeks,
                              onChanged: (v) => ref
                                  .read(semesterFormProvider.notifier)
                                  .setCurrentWeekOverride(v),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (!isEdit) ...[
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  title: const Text('保存后设为当前学期'),
                  value: _activate,
                  onChanged: (v) => setState(() => _activate = v),
                ),
              ],
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    AppHaptics.confirm();
                    await ref.read(semesterFormProvider.notifier).save(
                          activate: _activate,
                        );
                    if (context.mounted) Navigator.of(context).pop(true);
                  },
                  child: Text(isEdit ? '保存' : '创建'),
                ),
              ),
              if (isEdit) ...[
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    onPressed: () => _delete(context, ref),
                    child: Text(
                      '删除学期',
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    AppHaptics.warning();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除学期'),
        content: const Text('该学期下的课程也会一并删除，且不可撤销。'),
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
      await ref.read(semesterFormProvider.notifier).delete();
      if (context.mounted) Navigator.of(context).pop(true);
    }
  }
}

class _Row extends StatelessWidget {
  final String label;
  final Widget child;
  const _Row({required this.label, required this.child});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            SizedBox(
              width: 82,
              child: Text(
                label,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
            Expanded(
              child: Align(alignment: Alignment.centerRight, child: child),
            ),
          ],
        ),
      );
}

class _Stepper extends StatelessWidget {
  final int value;
  final int min;
  final int max;
  final void Function(int) onChanged;
  const _Stepper({
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(Icons.remove_circle_outline_rounded, size: 22),
            visualDensity: VisualDensity.compact,
            onPressed: value > min
                ? () {
                    AppHaptics.tap();
                    onChanged(value - 1);
                  }
                : null,
          ),
          SizedBox(
            width: 28,
            child: Center(
              child: Text(
                '$value',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontFeatures: kTabularFigures,
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add_circle_outline_rounded, size: 22),
            visualDensity: VisualDensity.compact,
            onPressed: value < max
                ? () {
                    AppHaptics.tap();
                    onChanged(value + 1);
                  }
                : null,
          ),
        ],
      );
}
