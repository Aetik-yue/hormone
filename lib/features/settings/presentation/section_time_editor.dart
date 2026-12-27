import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hormone/core/constants/app_constants.dart';
import 'package:hormone/core/motion/app_motion.dart';
import 'package:hormone/core/theme/app_theme.dart';
import '../application/section_times_provider.dart';
import '../domain/section_time_shift.dart';

/// 可选的课时时长（分钟）。
const _durationOptions = [30, 35, 40, 45, 50, 60, 90, 120];

/// 节次时间编辑器（Bottom Sheet）。
class SectionTimeEditor extends ConsumerStatefulWidget {
  const SectionTimeEditor({super.key});

  @override
  ConsumerState<SectionTimeEditor> createState() => _SectionTimeEditorState();
}

class _SectionTimeEditorState extends ConsumerState<SectionTimeEditor> {
  bool _shiftFollowing = true;

  @override
  Widget build(BuildContext context) {
    final times = ref.watch(sectionTimesProvider);
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 12, 12),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text('节次时间设置', style: theme.textTheme.titleMedium),
                  TextButton.icon(
                    onPressed: () {
                      AppHaptics.tap();
                      _showTemplatePicker(context, ref);
                    },
                    icon: const Icon(
                      Icons.auto_awesome_mosaic_outlined,
                      size: 16,
                    ),
                    label: const Text('模板'),
                  ),
                  TextButton(
                    onPressed: () {
                      AppHaptics.confirm();
                      ref.read(sectionTimesProvider.notifier).resetToDefault();
                    },
                    child: const Text('恢复默认'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
                itemCount: AppConstants.maxSections + 1,
                itemBuilder: (context, i) {
                  if (i == 0) {
                    // 使用 Material 包裹 SwitchListTile，避免背景 DecoratedBox 遮挡水波纹。
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Material(
                        color: palette.surfaceSubtle.withAlpha(155),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(color: palette.cardBorder),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: SwitchListTile(
                          title: const Text('后续节次同步顺延'),
                          subtitle: const Text(
                            '修改第一节开始时间时，所有已设置节次一起前移或后移，保留课长、课间和午休间隔。',
                          ),
                          value: _shiftFollowing,
                          onChanged: (value) {
                            AppHaptics.tap();
                            setState(() => _shiftFollowing = value);
                          },
                        ),
                      ),
                    );
                  }
                  final section = i;
                  final sectionTime = times[section];
                  final startTime = sectionTime?.startTime ?? '';
                  final duration = sectionTime?.durationMinutes ??
                      AppConstants.defaultSectionDuration;
                  final endTime = sectionTime?.endTime ?? '';
                  final configured = startTime.isNotEmpty;

                  return Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: palette.cardBorder),
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        SizedBox(
                          width: MediaQuery.textScalerOf(context).scale(56),
                          child: Text(
                            '第 $section 节',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              fontFeatures: kTabularFigures,
                            ),
                          ),
                        ),
                        TactileBounce(
                          pressedScale: 0.92,
                          child: InkWell(
                            key: ValueKey('section-start-$section'),
                            borderRadius: BorderRadius.circular(9),
                            onTap: () {
                              AppHaptics.tap();
                              _pickTime(context, section, startTime);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: configured
                                    ? theme.colorScheme.primaryContainer
                                        .withAlpha(135)
                                    : palette.surfaceSubtle,
                                border: Border.all(
                                  color: configured
                                      ? theme.colorScheme.primary.withAlpha(90)
                                      : palette.cardBorder,
                                ),
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Text(
                                configured ? startTime : '未设置',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: configured
                                      ? theme.colorScheme.onPrimaryContainer
                                      : theme.colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: kTabularFigures,
                                ),
                              ),
                            ),
                          ),
                        ),
                        DropdownButton<int>(
                          value: _durationOptions.contains(duration)
                              ? duration
                              : null,
                          underline: const SizedBox.shrink(),
                          items: _durationOptions
                              .map(
                                (d) => DropdownMenuItem(
                                  value: d,
                                  child: Text(
                                    '$d 分',
                                    style: const TextStyle(
                                      fontFeatures: kTabularFigures,
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              AppHaptics.tap();
                              ref
                                  .read(sectionTimesProvider.notifier)
                                  .setSectionDuration(section, v);
                            }
                          },
                        ),
                        Text(
                          endTime.isNotEmpty ? '→ $endTime' : '',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontFeatures: kTabularFigures,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _pickTime(
    BuildContext context,
    int section,
    String current,
  ) async {
    final parts = current.split(':');
    final initial = parts.length == 2
        ? TimeOfDay(
            hour: int.tryParse(parts[0]) ?? 8,
            minute: int.tryParse(parts[1]) ?? 0,
          )
        : const TimeOfDay(hour: 8, minute: 0);

    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      helpText:
          section == 1 && _shiftFollowing ? '调整第一节并同步顺延' : '设置第 $section 节开始时间',
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        );
      },
    );
    if (picked != null && mounted) {
      final timeStr =
          '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
      final notifier = ref.read(sectionTimesProvider.notifier);
      try {
        if (section == 1 && _shiftFollowing) {
          await notifier.shiftFromFirstStart(timeStr);
        } else {
          await notifier.setSectionStart(section, timeStr);
        }
        AppHaptics.confirm();
      } on SectionTimeShiftException catch (error) {
        AppHaptics.warning();
        if (!context.mounted) return;
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('无法同步顺延'),
            content: Text(error.message),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('知道了'),
              ),
            ],
          ),
        );
      }
    }
  }

  void _showTemplatePicker(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        return SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('选择节次模板', style: theme.textTheme.titleMedium),
                ),
              ),
              const Divider(height: 1),
              ...sectionTimeTemplates.map(
                (template) => ListTile(
                  leading: Icon(
                    Icons.schedule_rounded,
                    color: theme.colorScheme.primary,
                  ),
                  title: Text(template.name),
                  subtitle: Text(
                    '${template.duration} 分钟/节 · 共 ${template.startTimes.length} 节',
                  ),
                  onTap: () {
                    AppHaptics.confirm();
                    ref
                        .read(sectionTimesProvider.notifier)
                        .applyTemplate(template);
                    Navigator.of(ctx).pop();
                  },
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }
}
