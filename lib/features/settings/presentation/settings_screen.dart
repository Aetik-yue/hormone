import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:hormone/core/models/course.dart';
import 'package:hormone/core/models/semester.dart';
import 'package:hormone/core/motion/app_motion.dart';
import 'package:hormone/core/theme/app_theme.dart';
import 'package:hormone/data/providers/database_providers.dart';
import 'package:hormone/data/repositories/backup_repository.dart';
import 'package:hormone/features/import/data/school_adapter.dart';
import 'package:hormone/features/notification/application/notification_service.dart';
import 'package:hormone/features/notification/application/reminder_settings_provider.dart';
import 'package:hormone/features/schedule/application/schedule_providers.dart';
import 'package:hormone/features/semester/application/semester_providers.dart';
import 'package:hormone/features/update/application/app_update_controller.dart';
import 'package:hormone/features/update/presentation/update_dialog.dart';
import '../application/export_service.dart';
import '../application/section_times_provider.dart';
import '../application/theme_mode_provider.dart';
import 'section_time_editor.dart';

/// 项目 GitHub 仓库地址（支持我们）。
const String _githubUrl = 'https://github.com/Aetik-yue/hormone';

/// 设置页：素纸单色线框 + 克制排版留白 + 直观实时状态值。
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static final Future<String> _versionFuture = PackageInfo.fromPlatform().then(
    (p) => 'v${p.version} (${p.buildNumber})',
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final mode = ref.watch(themeModeProvider);
    final reminder = ref.watch(reminderSettingsProvider);
    final appUpdate = ref.watch(appUpdateControllerProvider);
    final activeSemester = ref.watch(activeSemesterProvider).valueOrNull;
    final courses =
        ref.watch(scheduleCoursesProvider).valueOrNull ?? const <Course>[];
    final sectionTimes = ref.watch(sectionTimesProvider);
    final today = ref.watch(scheduleDateProvider);

    final configuredSections = sectionTimes.values
        .where((t) => t.startTime.isNotEmpty)
        .toList(growable: false);
    final firstStart = sectionTimes[1]?.startTime ?? '';
    final sectionSummary = configuredSections.isEmpty
        ? '未配置作息'
        : '${firstStart.isNotEmpty ? '$firstStart 起' : '已配置'} · ${configuredSections.length} 节';

    return Scaffold(
      appBar: AppBar(
        title: const Text('设置'),
        centerTitle: false,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: '返回',
          onPressed: () {
            AppHaptics.tap();
            context.pop();
          },
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 40),
        children: [
          // ── 当前学期扉页概览卡（纯纸面 + 2px 细进度线） ──
          _SemesterSummaryCard(
            semester: activeSemester,
            courseCount: courses.length,
            today: today,
            onTap: () {
              AppHaptics.cardPress();
              context.push('/semester');
            },
          ),
          const SizedBox(height: 12),

          // ── 高频双项快捷卡（单色线框图标 + 实时状态） ──
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _QuickSettingCard(
                    icon: Icons.schedule_outlined,
                    title: '自定义节次时间',
                    value: sectionSummary,
                    onTap: () {
                      AppHaptics.cardPress();
                      _showSectionTimeEditor(context, ref);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _QuickSettingCard(
                    icon: Icons.school_outlined,
                    title: '从教务系统导入',
                    value: '已适配 ${schoolAdapters.length} 所高校',
                    onTap: () {
                      AppHaptics.cardPress();
                      context.push('/import/webview');
                    },
                  ),
                ),
              ],
            ),
          ),

          // ── 外观 ──
          const _SectionHeader('外观'),
          _AppearanceCard(
            mode: mode,
            onChanged: (next) {
              AppHaptics.tap();
              ref.read(themeModeProvider.notifier).setThemeMode(next);
            },
          ),

          // ── 提醒 ──
          const _SectionHeader('提醒'),
          _ReminderCard(
            reminder: reminder,
            onToggle: (v) async {
              AppHaptics.tap();
              if (!v) {
                await ref
                    .read(reminderSettingsProvider.notifier)
                    .setEnabled(false);
                return;
              }
              final granted = await ref
                  .read(notificationServiceProvider)
                  .requestPermission();
              if (!context.mounted) return;
              if (!granted) {
                AppHaptics.warning();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('需要通知权限才能开启课前提醒，请在系统设置中授权'),
                  ),
                );
                return;
              }
              AppHaptics.confirm();
              await ref
                  .read(reminderSettingsProvider.notifier)
                  .setEnabled(true);
            },
            onSelectLead: (minutes) {
              AppHaptics.tap();
              ref
                  .read(reminderSettingsProvider.notifier)
                  .setLeadMinutes(minutes);
            },
          ),

          // ── 数据与备份 ──
          const _SectionHeader('数据与备份'),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                _SettingsRow(
                  icon: Icons.file_download_outlined,
                  title: '导入课程',
                  subtitle: '从 .ics 日历或 .json 文件批量导入',
                  onTap: () => context.push('/import'),
                ),
                const Divider(height: 1, indent: 52),
                _SettingsRow(
                  icon: Icons.menu_book_outlined,
                  title: '课程抓取使用说明',
                  subtitle: '登录教务到核对导入的操作指引',
                  onTap: () => context.push('/import/guide'),
                ),
                const Divider(height: 1, indent: 52),
                _SettingsRow(
                  icon: Icons.file_upload_outlined,
                  title: '导出备份',
                  subtitle: '将全部学期与课程导出为 JSON 分享保存',
                  onTap: () => _exportData(context, ref),
                ),
                const Divider(height: 1, indent: 52),
                _SettingsRow(
                  icon: Icons.settings_backup_restore_rounded,
                  title: '从备份恢复',
                  subtitle: '用导出的 JSON 备份替换当前全部数据',
                  onTap: () => _restoreData(context, ref),
                ),
              ],
            ),
          ),

          // ── 关于 ──
          const _SectionHeader('关于'),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                _SettingsRow(
                  icon: Icons.system_update_alt_rounded,
                  title: '检查更新',
                  subtitle: _updateSubtitle(appUpdate),
                  trailing: _UpdateStatusIndicator(state: appUpdate),
                  onTap: appUpdate.isBusy
                      ? null
                      : () => _checkForUpdates(context, ref, appUpdate),
                ),
                const Divider(height: 1, indent: 52),
                _SettingsRow(
                  icon: Icons.code_rounded,
                  title: 'GitHub 仓库',
                  subtitle: '开源代码、问题反馈与更新记录',
                  trailing: Icon(
                    Icons.north_east_rounded,
                    size: 17,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  onTap: () => _openGithub(context),
                ),
                const Divider(height: 1, indent: 52),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 2,
                  ),
                  leading: Icon(
                    Icons.info_outline_rounded,
                    size: 20,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  title: const Text('版本'),
                  trailing: FutureBuilder<String>(
                    future: _versionFuture,
                    builder: (context, snap) => Text(
                      snap.data ?? '…',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFeatures: kTabularFigures,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── 安静的文字页脚 ──
          const SizedBox(height: 28),
          Center(
            child: Text(
              'Hormone  ·  纯粹、轻盈的大学课程表',
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant.withAlpha(165),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _updateSubtitle(AppUpdateState state) {
    switch (state.status) {
      case AppUpdateStatus.idle:
        return '自动检查正式版本，也可手动检查';
      case AppUpdateStatus.checking:
        return '正在检查新版本…';
      case AppUpdateStatus.updateAvailable:
        return '可更新至 ${state.release?.tagName ?? '新版本'}';
      case AppUpdateStatus.upToDate:
        return '已是最新版本${state.installedVersion == null ? '' : ' · v${state.installedVersion}'}';
      case AppUpdateStatus.downloading:
        return '正在下载 ${(state.progress * 100).round()}%';
      case AppUpdateStatus.installing:
        return '安装包已下载，请在系统页面确认安装';
      case AppUpdateStatus.failed:
        return state.message ?? '更新失败，点按重试';
    }
  }

  Future<void> _checkForUpdates(
    BuildContext context,
    WidgetRef ref,
    AppUpdateState currentState,
  ) async {
    if (currentState.release != null &&
        (currentState.status == AppUpdateStatus.updateAvailable ||
            currentState.status == AppUpdateStatus.failed)) {
      await showAppUpdateDialog(context, currentState.release!);
      return;
    }

    final release =
        await ref.read(appUpdateControllerProvider.notifier).checkForUpdate();
    if (!context.mounted) return;
    if (release != null) {
      AppHaptics.confirm();
      await showAppUpdateDialog(context, release);
      return;
    }

    final result = ref.read(appUpdateControllerProvider);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(result.message ?? '未发现可用更新')),
    );
  }

  Future<void> _openGithub(BuildContext context) async {
    final uri = Uri.parse(_githubUrl);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('无法打开浏览器，请手动访问：$_githubUrl')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('打开失败：$e')),
        );
      }
    }
  }

  void _showSectionTimeEditor(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const SectionTimeEditor(),
    );
  }

  Future<void> _exportData(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(exportServiceProvider).exportToJson();
    } catch (e) {
      AppHaptics.warning();
      messenger.showSnackBar(SnackBar(content: Text('导出失败：$e')));
    }
  }

  Future<void> _restoreData(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.single;
    final bytes = file.bytes;
    if (bytes == null) {
      AppHaptics.warning();
      messenger.showSnackBar(const SnackBar(content: Text('无法读取所选文件')));
      return;
    }

    if (!context.mounted) return;
    final String jsonText;
    final int previewSemesters;
    try {
      jsonText = utf8.decode(bytes);
      final parsed = BackupFile.parse(jsonText);
      previewSemesters = parsed.semesters.length;
    } catch (e) {
      AppHaptics.warning();
      messenger.showSnackBar(SnackBar(content: Text('备份文件无效：$e')));
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('恢复备份？'),
        content: Text(
          '将用备份中的 $previewSemesters 个学期替换当前全部学期和课程，'
          '此操作不可撤销。确定继续吗？',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('恢复'),
          ),
        ],
      ),
    );
    if (confirm != true || !context.mounted) return;

    try {
      final restored = await ref
          .read(backupRepositoryProvider)
          .restore(jsonText);
      ref.invalidate(activeSemesterProvider);
      ref.invalidate(scheduleCoursesProvider);
      ref.invalidate(semestersProvider);
      AppHaptics.confirm();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '已恢复 ${restored.semesterCount} 个学期、${restored.courseCount} 门课程',
          ),
        ),
      );
    } catch (e) {
      AppHaptics.warning();
      messenger.showSnackBar(SnackBar(content: Text('恢复失败：$e')));
    }
  }
}

/// 素纸扉页式当前学期卡：干净的文字层级 + 2px 单色进度线，整卡直达学期管理。
class _SemesterSummaryCard extends StatelessWidget {
  final Semester? semester;
  final int courseCount;
  final DateTime today;
  final VoidCallback onTap;

  const _SemesterSummaryCard({
    required this.semester,
    required this.courseCount,
    required this.today,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);
    final name = (semester?.name.trim().isNotEmpty ?? false)
        ? semester!.name.trim()
        : '未设置学期';
    final totalWeeks = semester?.totalWeeks ?? 18;
    final week = semester?.weekOn(today) ?? 0;
    final statusText = semester == null
        ? '点击创建学期'
        : week < 1
            ? '未开学 · 共 $totalWeeks 周'
            : week > totalWeeks
                ? '已结束 · 共 $totalWeeks 周'
                : '第 $week / $totalWeeks 周';
    final progress = semester == null || week < 1
        ? 0.0
        : (week / totalWeeks).clamp(0.0, 1.0).toDouble();

    return TactileBounce(
      child: Material(
        color: theme.colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: palette.cardBorder, width: 0.9),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 15, 14, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '当前学期',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const Spacer(),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '管理',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(fontSize: 19),
                ),
                const SizedBox(height: 4),
                Text(
                  '$statusText  ·  $courseCount 门课程',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFeatures: kTabularFigures,
                  ),
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: SizedBox(
                    height: 2.5,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ColoredBox(color: palette.cardBorder),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: progress,
                            heightFactor: 1.0,
                            child: ColoredBox(color: theme.colorScheme.primary),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 素雅双列核心功能卡：单色线框图标 + 清晰文字与实时摘要。
class _QuickSettingCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final VoidCallback onTap;

  const _QuickSettingCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);

    return TactileBounce(
      child: Material(
        color: theme.colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: palette.cardBorder, width: 0.9),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 20, color: theme.colorScheme.onSurface),
                    const Spacer(),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  title,
                  style: theme.textTheme.titleSmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontFeatures: kTabularFigures,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 克制的素纸外观画廊：3 张以真实素纸与哑光墨石色渲染的微型课表缩略卡。
class _AppearanceCard extends StatelessWidget {
  final ThemeMode mode;
  final ValueChanged<ThemeMode> onChanged;

  const _AppearanceCard({required this.mode, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final effectiveDark = theme.brightness == Brightness.dark;
    final caption = switch (mode) {
      ThemeMode.system => '当前跟随系统使用${effectiveDark ? '深色' : '浅色'}外观',
      ThemeMode.light => '素纸浅色，日间查看更清爽',
      ThemeMode.dark => '哑光深色，夜间查课低眩光',
    };

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _ThemePreviewOption(
                  label: '跟随系统',
                  optionMode: ThemeMode.system,
                  selected: mode == ThemeMode.system,
                  onTap: () => onChanged(ThemeMode.system),
                ),
                const SizedBox(width: 10),
                _ThemePreviewOption(
                  label: '浅色模式',
                  optionMode: ThemeMode.light,
                  selected: mode == ThemeMode.light,
                  onTap: () => onChanged(ThemeMode.light),
                ),
                const SizedBox(width: 10),
                _ThemePreviewOption(
                  label: '深色模式',
                  optionMode: ThemeMode.dark,
                  selected: mode == ThemeMode.dark,
                  onTap: () => onChanged(ThemeMode.dark),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(caption, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _ThemePreviewOption extends StatelessWidget {
  final String label;
  final ThemeMode optionMode;
  final bool selected;
  final VoidCallback onTap;

  const _ThemePreviewOption({
    required this.label,
    required this.optionMode,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);

    return Expanded(
      child: TactileBounce(
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.fromLTRB(7, 7, 7, 8),
            decoration: BoxDecoration(
              color: selected ? palette.surfaceSubtle : Colors.transparent,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: selected ? theme.colorScheme.primary : palette.cardBorder,
                width: selected ? 1.35 : 0.85,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 42,
                  width: double.infinity,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: _MiniTimetableThumbnail(optionMode: optionMode),
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: selected
                        ? theme.colorScheme.onSurface
                        : theme.colorScheme.onSurfaceVariant,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniTimetableThumbnail extends StatelessWidget {
  final ThemeMode optionMode;
  const _MiniTimetableThumbnail({required this.optionMode});

  @override
  Widget build(BuildContext context) {
    if (optionMode == ThemeMode.system) {
      return const Row(
        children: [
          Expanded(child: _MiniTimetableHalf(dark: false)),
          Expanded(child: _MiniTimetableHalf(dark: true)),
        ],
      );
    }
    return _MiniTimetableHalf(dark: optionMode == ThemeMode.dark);
  }
}

class _MiniTimetableHalf extends StatelessWidget {
  final bool dark;
  const _MiniTimetableHalf({required this.dark});

  @override
  Widget build(BuildContext context) {
    final bg = dark ? AppColors.backgroundDark : AppColors.backgroundLight;
    final sheet = dark ? AppColors.surfaceDark : AppColors.surfaceLight;
    final slate = const Color(0xFF5D7B9D);
    final clay = const Color(0xFFC27A5E);
    final sage = const Color(0xFF5E8C7A);

    return ColoredBox(
      color: bg,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Container(
          decoration: BoxDecoration(
            color: sheet,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: dark ? AppColors.outlineDark : AppColors.outlineLight,
              width: 0.5,
            ),
          ),
          padding: const EdgeInsets.all(3.5),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 11,
                      decoration: BoxDecoration(
                        color: slate.withAlpha(dark ? 78 : 48),
                        borderRadius: BorderRadius.circular(2.5),
                        border: Border(left: BorderSide(color: slate, width: 1.8)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 3),
                  Expanded(
                    child: Container(
                      height: 11,
                      decoration: BoxDecoration(
                        color: clay.withAlpha(dark ? 78 : 48),
                        borderRadius: BorderRadius.circular(2.5),
                        border: Border(left: BorderSide(color: clay, width: 1.8)),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: Container(
                      height: 11,
                      decoration: BoxDecoration(
                        color: sage.withAlpha(dark ? 78 : 48),
                        borderRadius: BorderRadius.circular(2.5),
                        border: Border(left: BorderSide(color: sage, width: 1.8)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 3),
                  Expanded(
                    child: Container(
                      height: 11,
                      decoration: BoxDecoration(
                        color: (dark
                                ? AppColors.surfaceMutedDark
                                : AppColors.surfaceMutedLight),
                        borderRadius: BorderRadius.circular(2.5),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 课前提醒卡片：素雅单色线框 + 展开式凹槽分段选择条。
class _ReminderCard extends StatelessWidget {
  final ReminderSettings reminder;
  final ValueChanged<bool> onToggle;
  final ValueChanged<int> onSelectLead;

  const _ReminderCard({
    required this.reminder,
    required this.onToggle,
    required this.onSelectLead,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 2,
            ),
            secondary: Icon(
              Icons.notifications_none_rounded,
              size: 21,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            title: const Text('课前提醒'),
            subtitle: Text(
              reminder.enabled
                  ? '已开启 · 提前 ${reminder.leadMinutes} 分钟推送'
                  : '在每节课开始前提醒上课时间与教室',
              style: theme.textTheme.bodySmall?.copyWith(
                fontFeatures: kTabularFigures,
              ),
            ),
            value: reminder.enabled,
            onChanged: onToggle,
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            child: reminder.enabled
                ? Column(
                    children: [
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: palette.surfaceSubtle,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: reminderLeadOptions.map((minutes) {
                              final selected = reminder.leadMinutes == minutes;
                              return Expanded(
                                child: GestureDetector(
                                  onTap: () => onSelectLead(minutes),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 160),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? theme.colorScheme.surface
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(8),
                                      border: selected
                                          ? Border.all(
                                              color: palette.cardBorder,
                                              width: 0.75,
                                            )
                                          : null,
                                    ),
                                    child: Center(
                                      child: Text(
                                        '$minutes 分钟',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                          color: selected
                                              ? theme.colorScheme.onSurface
                                              : theme
                                                  .colorScheme.onSurfaceVariant,
                                          fontWeight: selected
                                              ? FontWeight.w600
                                              : FontWeight.w500,
                                          fontFeatures: kTabularFigures,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

class _UpdateStatusIndicator extends StatelessWidget {
  final AppUpdateState state;
  const _UpdateStatusIndicator({required this.state});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);

    if (state.isBusy) {
      return const SizedBox.square(
        dimension: 18,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    if (state.status == AppUpdateStatus.updateAvailable) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
        decoration: BoxDecoration(
          color: palette.liveAccentSoft,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          '有更新',
          style: theme.textTheme.labelSmall?.copyWith(
            color: palette.liveAccent,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }
    if (state.status == AppUpdateStatus.upToDate) {
      return Text(
        '已是最新',
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }
    return Icon(
      Icons.chevron_right_rounded,
      size: 18,
      color: theme.colorScheme.onSurfaceVariant,
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader(this.title);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 22, 4, 8),
      child: Text(
        title,
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  const _SettingsRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
      leading: Icon(
        icon,
        size: 20,
        color: theme.colorScheme.onSurfaceVariant,
      ),
      title: Text(
        title,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w500,
          fontSize: 15,
        ),
      ),
      subtitle: Text(subtitle),
      trailing: trailing ??
          Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
      onTap: onTap == null
          ? null
          : () {
              AppHaptics.tap();
              onTap!();
            },
    );
  }
}
