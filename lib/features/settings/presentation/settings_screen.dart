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

/// 设置页：按使用频率与人类认知模型分层排布。
///
/// 顶部呈现当前学期实时概览卡 → 黄金区双列 Bento 瓷砖（节次时间 / 教务导入）→
/// 所见即所得的迷你课表主题画廊 → 课前提醒动态卡片 → 导入与备份双操作区 →
/// 应用更新与轻盈品牌页脚。
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  /// 异步读取 App 版本号（如 "v1.2.6 (26)"）。
  static final Future<String> _versionFuture = PackageInfo.fromPlatform().then(
    (p) => 'v${p.version} (${p.buildNumber})',
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);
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
        ? '点击配置每日作息'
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
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 36),
        children: [
          // ── 1. 当前学期实时概览卡（一点直达学期管理） ──
          StaggeredEntrance(
            index: 0,
            child: _ActiveSemesterHeroCard(
              semester: activeSemester,
              courseCount: courses.length,
              today: today,
              onTap: () {
                AppHaptics.cardPress();
                context.push('/semester');
              },
            ),
          ),
          const SizedBox(height: 12),

          // ── 2. 高频核心双列 Bento 瓷砖（节次作息 + 教务一键抓取） ──
          StaggeredEntrance(
            index: 1,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _BentoFeatureTile(
                      icon: Icons.schedule_rounded,
                      accent: theme.colorScheme.primary,
                      title: '自定义节次时间',
                      highlight: sectionSummary,
                      caption: '调首节自动顺延',
                      onTap: () {
                        AppHaptics.cardPress();
                        _showSectionTimeEditor(context, ref);
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _BentoFeatureTile(
                      icon: Icons.school_rounded,
                      accent: const Color(0xFF2EAD76),
                      title: '从教务系统导入',
                      highlight: '已适配 ${schoolAdapters.length} 所高校',
                      caption: '登录一键抓取课表',
                      onTap: () {
                        AppHaptics.cardPress();
                        context.push('/import/webview');
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── 3. 外观与显示（可视化主题缩略画廊） ──
          const _SectionHeader(title: '外观与显示', subtitle: '即时切换日间与夜间配色'),
          StaggeredEntrance(
            index: 2,
            child: _VisualThemeStudioCard(
              mode: mode,
              onChanged: (next) {
                AppHaptics.tap();
                ref.read(themeModeProvider.notifier).setThemeMode(next);
              },
            ),
          ),

          // ── 4. 课前提醒（独立动态展开卡片） ──
          const _SectionHeader(title: '上课提醒', subtitle: '课前准时推送课程与教室'),
          StaggeredEntrance(
            index: 3,
            child: _ReminderCard(
              reminder: reminder,
              accent: palette.liveAccent,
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
          ),

          // ── 5. 课表数据与备份（备份恢复双按钮 + 文件导入与指引） ──
          const _SectionHeader(title: '数据与迁移', subtitle: '多端导入与本地安全备份'),
          StaggeredEntrance(
            index: 4,
            child: Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: _CompactActionTile(
                              icon: Icons.file_upload_outlined,
                              accent: const Color(0xFF0E9F8B),
                              title: '导出备份',
                              subtitle: 'JSON 分享保存',
                              onTap: () {
                                AppHaptics.cardPress();
                                _exportData(context, ref);
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _CompactActionTile(
                              icon: Icons.settings_backup_restore_rounded,
                              accent: const Color(0xFFE68A2E),
                              title: '从备份恢复',
                              subtitle: '导入覆盖还原',
                              onTap: () {
                                AppHaptics.cardPress();
                                _restoreData(context, ref);
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Divider(height: 1),
                  _SettingsTile(
                    icon: Icons.file_download_outlined,
                    accent: const Color(0xFF6E6BF2),
                    title: '导入课程',
                    subtitle: '从 .ics 日历或 .json 模板批量导入',
                    onTap: () => context.push('/import'),
                  ),
                  const Divider(height: 1, indent: 64),
                  _SettingsTile(
                    icon: Icons.menu_book_outlined,
                    accent: const Color(0xFF2D8CE0),
                    title: '课程抓取使用说明',
                    subtitle: '查看从登录教务到核对导入的完整步骤',
                    onTap: () => context.push('/import/guide'),
                  ),
                ],
              ),
            ),
          ),

          // ── 6. 应用更新与开源社区 ──
          const _SectionHeader(title: '应用与关于'),
          StaggeredEntrance(
            index: 5,
            child: Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  _SettingsTile(
                    icon: Icons.system_update_alt_rounded,
                    accent: appUpdate.status == AppUpdateStatus.updateAvailable
                        ? palette.liveAccent
                        : theme.colorScheme.primary,
                    title: '检查更新',
                    subtitle: _updateSubtitle(appUpdate),
                    trailing: _UpdateTrailingBadge(state: appUpdate),
                    onTap: appUpdate.isBusy
                        ? null
                        : () => _checkForUpdates(context, ref, appUpdate),
                  ),
                  const Divider(height: 1, indent: 64),
                  _SettingsTile(
                    icon: Icons.code_rounded,
                    accent: const Color(0xFF5C6B84),
                    title: 'GitHub 仓库',
                    subtitle: '开源共建，欢迎 Star 与反馈 Issue',
                    trailing: Icon(
                      Icons.north_east_rounded,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    onTap: () => _openGithub(context),
                  ),
                ],
              ),
            ),
          ),

          // ── 7. 轻盈品牌页脚 ──
          const SizedBox(height: 24),
          StaggeredEntrance(
            index: 6,
            child: Center(
              child: FutureBuilder<String>(
                future: _versionFuture,
                builder: (context, snap) {
                  final version = snap.data ?? '…';
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              gradient: harmonizedAccentGradient(
                                theme.colorScheme.primary,
                                brightness: theme.brightness,
                                hueShift: 20,
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Icon(
                              Icons.calendar_view_week_rounded,
                              size: 12,
                              color: theme.colorScheme.onPrimary,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Flexible(
                            child: Text(
                              'Hormone  ·  $version',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontFeatures: kTabularFigures,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '纯粹、轻盈的大学课程表',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color:
                              theme.colorScheme.onSurfaceVariant.withAlpha(170),
                        ),
                      ),
                    ],
                  );
                },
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
        return '每天自动检查 GitHub 正式版本，也可手动检查';
      case AppUpdateStatus.checking:
        return '正在检查新版本…';
      case AppUpdateStatus.updateAvailable:
        return '发现新版本 ${state.release?.tagName ?? ''}，点击更新';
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

  /// 打开 GitHub 仓库页面（外部浏览器）。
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

  /// 选择备份文件 → UTF-8 解码与校验 → 确认覆盖 → 全量恢复。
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

/// 顶部当前学期概览卡：一眼掌握当前学期名称、周进度与课程数，整卡直达学期管理。
class _ActiveSemesterHeroCard extends StatelessWidget {
  final Semester? semester;
  final int courseCount;
  final DateTime today;
  final VoidCallback onTap;

  const _ActiveSemesterHeroCard({
    required this.semester,
    required this.courseCount,
    required this.today,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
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
      pressedScale: 0.97,
      child: Container(
        decoration: BoxDecoration(
          gradient: harmonizedAccentGradient(
            colors.primary,
            brightness: theme.brightness,
            hueShift: 22,
          ),
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: colors.primary.withAlpha(isDark ? 90 : 70),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            splashColor: Colors.white.withAlpha(42),
            child: Stack(
              children: [
                Positioned(
                  right: -24,
                  top: -30,
                  child: Container(
                    width: 112,
                    height: 112,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withAlpha(isDark ? 16 : 26),
                    ),
                  ),
                ),
                Positioned(
                  right: 48,
                  bottom: -44,
                  child: Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withAlpha(isDark ? 12 : 18),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: colors.onPrimary.withAlpha(32),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '当前学期',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.onPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '学期管理',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: colors.onPrimary.withAlpha(225),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 2),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 18,
                                color: colors.onPrimary.withAlpha(225),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: colors.onPrimary,
                          fontSize: 21,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '$statusText  ·  $courseCount 门课程',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onPrimary.withAlpha(220),
                          fontWeight: FontWeight.w600,
                          fontFeatures: kTabularFigures,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: SizedBox(
                          height: 5,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              ColoredBox(color: colors.onPrimary.withAlpha(48)),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: FractionallySizedBox(
                                  widthFactor: progress,
                                  child: ColoredBox(color: colors.onPrimary),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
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

/// 黄金区双列 Bento 功能瓷砖：大触控面、独立语义色与实时状态副标。
class _BentoFeatureTile extends StatelessWidget {
  final IconData icon;
  final Color accent;
  final String title;
  final String highlight;
  final String caption;
  final VoidCallback onTap;

  const _BentoFeatureTile({
    required this.icon,
    required this.accent,
    required this.title,
    required this.highlight,
    required this.caption,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return TactileBounce(
      pressedScale: 0.95,
      child: Material(
        color: theme.colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: palette.cardBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          splashColor: accent.withAlpha(32),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        gradient: harmonizedAccentGradient(
                          accent,
                          brightness: theme.brightness,
                          hueShift: 16,
                        ),
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: accent.withAlpha(isDark ? 70 : 52),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Icon(icon, size: 20, color: Colors.white),
                    ),
                    const Spacer(),
                    Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 13,
                      color: theme.colorScheme.onSurfaceVariant.withAlpha(155),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  highlight,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w700,
                    fontFeatures: kTabularFigures,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  caption,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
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

/// 可视化主题选择卡：3 张迷你课表缩略预览卡，所见即所得切换系统/浅色/深色。
class _VisualThemeStudioCard extends StatelessWidget {
  final ThemeMode mode;
  final ValueChanged<ThemeMode> onChanged;

  const _VisualThemeStudioCard({
    required this.mode,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final effectiveDark = theme.brightness == Brightness.dark;
    final caption = switch (mode) {
      ThemeMode.system => '当前跟随系统使用${effectiveDark ? '深色' : '浅色'}外观',
      ThemeMode.light => '晨间纸张浅色，明亮通透适合日间扫视',
      ThemeMode.dark => '夜间低眩光深色，寝室熄灯查课更护眼',
    };

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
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
            Row(
              children: [
                Icon(
                  effectiveDark
                      ? Icons.dark_mode_rounded
                      : Icons.light_mode_rounded,
                  size: 14,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    caption,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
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
    final primary = theme.colorScheme.primary;

    return Expanded(
      child: TactileBounce(
        pressedScale: 0.94,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 9),
            decoration: BoxDecoration(
              color: selected
                  ? theme.colorScheme.primaryContainer.withAlpha(
                      theme.brightness == Brightness.dark ? 115 : 135,
                    )
                  : palette.surfaceSubtle.withAlpha(140),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? primary : palette.cardBorder,
                width: selected ? 1.6 : 1,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 44,
                  width: double.infinity,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: _MiniTimetableThumbnail(optionMode: optionMode),
                  ),
                ),
                const SizedBox(height: 7),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (selected) ...[
                      Icon(Icons.check_circle_rounded, size: 13, color: primary),
                      const SizedBox(width: 3),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: selected
                              ? theme.colorScheme.onPrimaryContainer
                              : theme.colorScheme.onSurface,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w600,
                        ),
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

/// 渲染在外观卡片里的微型课表缩略图，让主题切换所见即所得。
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
    final bar = dark ? AppColors.primaryDark : AppColors.primaryLight;
    final coral = dark ? AppColors.accentDark : AppColors.accentLight;
    final mint = dark ? const Color(0xFF4FD1B5) : const Color(0xFF3FBFA8);

    return ColoredBox(
      color: bg,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Container(
          decoration: BoxDecoration(
            color: sheet,
            borderRadius: BorderRadius.circular(5),
          ),
          padding: const EdgeInsets.all(4),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 11,
                      decoration: BoxDecoration(
                        color: bar.withAlpha(dark ? 115 : 68),
                        borderRadius: BorderRadius.circular(3),
                        border: Border(
                          left: BorderSide(color: bar, width: 2),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 3),
                  Expanded(
                    child: Container(
                      height: 11,
                      decoration: BoxDecoration(
                        color: coral.withAlpha(dark ? 115 : 68),
                        borderRadius: BorderRadius.circular(3),
                        border: Border(
                          left: BorderSide(color: coral, width: 2),
                        ),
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
                        color: mint.withAlpha(dark ? 115 : 68),
                        borderRadius: BorderRadius.circular(3),
                        border: Border(
                          left: BorderSide(color: mint, width: 2),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 3),
                  Expanded(
                    child: Container(
                      height: 11,
                      decoration: BoxDecoration(
                        color: bar.withAlpha(dark ? 75 : 42),
                        borderRadius: BorderRadius.circular(3),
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

/// 课前提醒卡片：开关顺滑展开提前提醒分钟胶囊。
class _ReminderCard extends StatelessWidget {
  final ReminderSettings reminder;
  final Color accent;
  final ValueChanged<bool> onToggle;
  final ValueChanged<int> onSelectLead;

  const _ReminderCard({
    required this.reminder,
    required this.accent,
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
              horizontal: 14,
              vertical: 4,
            ),
            secondary: _TintedIconBadge(
              icon: Icons.notifications_active_outlined,
              accent: accent,
            ),
            title: Text(
              '课前提醒',
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              reminder.enabled
                  ? '已开启 · 提前 ${reminder.leadMinutes} 分钟通知'
                  : '在每节课开始前几分钟提醒你',
              style: theme.textTheme.bodySmall?.copyWith(
                color: reminder.enabled
                    ? accent
                    : theme.colorScheme.onSurfaceVariant,
                fontWeight: reminder.enabled ? FontWeight.w600 : null,
                fontFeatures: kTabularFigures,
              ),
            ),
            value: reminder.enabled,
            onChanged: onToggle,
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            child: reminder.enabled
                ? Column(
                    children: [
                      const Divider(height: 1, indent: 14, endIndent: 14),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '提前提醒时间',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: List.generate(
                                reminderLeadOptions.length,
                                (i) {
                                  final minutes = reminderLeadOptions[i];
                                  final selected =
                                      reminder.leadMinutes == minutes;
                                  return Expanded(
                                    child: Padding(
                                      padding: EdgeInsets.only(
                                        right: i ==
                                                reminderLeadOptions.length - 1
                                            ? 0
                                            : 8,
                                      ),
                                      child: TactileBounce(
                                        pressedScale: 0.92,
                                        child: AnimatedContainer(
                                          duration:
                                              const Duration(milliseconds: 180),
                                          decoration: BoxDecoration(
                                            gradient: selected
                                                ? harmonizedAccentGradient(
                                                    accent,
                                                    brightness:
                                                        theme.brightness,
                                                    hueShift: -10,
                                                  )
                                                : null,
                                            color: selected
                                                ? null
                                                : palette.surfaceSubtle,
                                            borderRadius:
                                                BorderRadius.circular(11),
                                            border: Border.all(
                                              color: selected
                                                  ? Colors.transparent
                                                  : palette.cardBorder,
                                            ),
                                          ),
                                          child: Material(
                                            color: Colors.transparent,
                                            borderRadius:
                                                BorderRadius.circular(11),
                                            clipBehavior: Clip.antiAlias,
                                            child: InkWell(
                                              onTap: () =>
                                                  onSelectLead(minutes),
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  vertical: 9,
                                                ),
                                                child: Center(
                                                  child: Text(
                                                    '$minutes 分',
                                                    style: theme
                                                        .textTheme.labelMedium
                                                        ?.copyWith(
                                                      color: selected
                                                          ? Colors.white
                                                          : theme.colorScheme
                                                              .onSurface,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      fontFeatures:
                                                          kTabularFigures,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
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

/// 数据卡内并排的紧凑操作瓷砖（导出备份 / 从备份恢复）。
class _CompactActionTile extends StatelessWidget {
  final IconData icon;
  final Color accent;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _CompactActionTile({
    required this.icon,
    required this.accent,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return TactileBounce(
      pressedScale: 0.95,
      child: Material(
        color: Color.alphaBlend(
          accent.withAlpha(isDark ? 36 : 20),
          palette.surfaceSubtle,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: accent.withAlpha(isDark ? 80 : 52),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          splashColor: accent.withAlpha(36),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: accent.withAlpha(isDark ? 64 : 34),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(icon, size: 18, color: accent),
                    ),
                    const Spacer(),
                    Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 12,
                      color: accent.withAlpha(170),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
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

class _UpdateTrailingBadge extends StatelessWidget {
  final AppUpdateState state;
  const _UpdateTrailingBadge({required this.state});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = HormonePalette.of(context);

    if (state.isBusy) {
      return const SizedBox.square(
        dimension: 20,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    if (state.status == AppUpdateStatus.updateAvailable) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          gradient: harmonizedAccentGradient(
            palette.liveAccent,
            brightness: theme.brightness,
            hueShift: -10,
          ),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          '有更新',
          style: theme.textTheme.labelSmall?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    }
    if (state.status == AppUpdateStatus.upToDate) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          color: AppColors.success.withAlpha(32),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          '最新',
          style: theme.textTheme.labelSmall?.copyWith(
            color: AppColors.success,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    }
    return Icon(
      Icons.chevron_right_rounded,
      color: theme.colorScheme.onSurfaceVariant,
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;

  const _SectionHeader({required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 2,
        children: [
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          if (subtitle != null)
            Text(
              subtitle!,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final Color accent;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  const _SettingsTile({
    required this.icon,
    required this.accent,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      leading: _TintedIconBadge(icon: icon, accent: accent),
      title: Text(
        title,
        style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(subtitle),
      trailing: trailing ??
          Icon(
            Icons.chevron_right_rounded,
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

class _TintedIconBadge extends StatelessWidget {
  final IconData icon;
  final Color accent;

  const _TintedIconBadge({required this.icon, required this.accent});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: accent.withAlpha(isDark ? 56 : 30),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, size: 20, color: accent),
    );
  }
}
