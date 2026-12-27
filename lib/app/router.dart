import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:hormone/core/motion/app_motion.dart';
import 'package:hormone/features/course/application/course_form_provider.dart';
import 'package:hormone/features/course/presentation/course_edit_screen.dart';
import 'package:hormone/features/import/presentation/course_capture_guide_screen.dart';
import 'package:hormone/features/import/presentation/import_screen.dart';
import 'package:hormone/features/import/presentation/webview_import_screen.dart';
import 'package:hormone/features/schedule/presentation/schedule_screen.dart';
import 'package:hormone/features/semester/presentation/semester_screen.dart';
import 'package:hormone/features/settings/presentation/settings_screen.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

final appRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: '/',
  routes: [
    GoRoute(path: '/', builder: (context, state) => const ScheduleScreen()),
    GoRoute(
      path: '/course/edit',
      pageBuilder: (context, state) {
        final extra = state.extra;
        final String? courseId = extra is String ? extra : null;
        final CourseQuickCreateDraft? draft =
            extra is CourseQuickCreateDraft ? extra : null;
        return buildFluidRoutePage(
          key: state.pageKey,
          style: FluidTransitionStyle.modalLift,
          child: CourseEditScreen(courseId: courseId, quickDraft: draft),
        );
      },
    ),
    GoRoute(
      path: '/semester',
      pageBuilder: (context, state) => buildFluidRoutePage(
        key: state.pageKey,
        child: const SemesterScreen(),
      ),
    ),
    GoRoute(
      path: '/import',
      pageBuilder: (context, state) => buildFluidRoutePage(
        key: state.pageKey,
        child: const ImportScreen(),
      ),
    ),
    GoRoute(
      path: '/import/guide',
      pageBuilder: (context, state) => buildFluidRoutePage(
        key: state.pageKey,
        child: const CourseCaptureGuideScreen(),
      ),
    ),
    GoRoute(
      path: '/import/webview',
      pageBuilder: (context, state) => buildFluidRoutePage(
        key: state.pageKey,
        child: const WebviewImportScreen(),
      ),
    ),
    GoRoute(
      path: '/settings',
      pageBuilder: (context, state) => buildFluidRoutePage(
        key: state.pageKey,
        child: const SettingsScreen(),
      ),
    ),
  ],
  errorBuilder: (context, state) =>
      Scaffold(body: Center(child: Text('页面未找到: ${state.uri}'))),
);
