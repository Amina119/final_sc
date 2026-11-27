import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/auth/permissions.dart';
import '../core/l10n/app_localizations.dart';
import '../core/providers.dart';
import '../core/widgets/state_views.dart';
import '../features/academics/presentation/academics_screen.dart';
import '../features/academics/presentation/group_detail_screen.dart';
import '../features/alerts/presentation/alerts_screen.dart';
import '../features/attendance/presentation/attendance_screens.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/cards/presentation/cards_screen.dart';
import '../features/dashboard/presentation/dashboard_screen.dart';
import '../features/devices/presentation/devices_screen.dart';
import '../features/exams/data/exam_models.dart';
import '../features/exams/presentation/exams_screens.dart';
import '../features/fee_plans/data/fee_plan_models.dart';
import '../features/fee_plans/presentation/fee_plan_form_screen.dart';
import '../features/fee_plans/presentation/fee_plans_screen.dart';
import '../features/imports/data/import_models.dart';
import '../features/imports/presentation/import_preview_screen.dart';
import '../features/imports/presentation/imports_screen.dart';
import '../features/reports/presentation/reports_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/students/data/student_models.dart';
import '../features/students/presentation/student_form_screen.dart';
import '../features/students/presentation/student_profile_screen.dart';
import '../features/students/presentation/students_list_screen.dart';
import 'routes.dart';

int? _id(GoRouterState state) => int.tryParse(state.pathParameters['id'] ?? '');

Widget _notFound(BuildContext context) => Scaffold(
      appBar: AppBar(),
      body: EmptyView(message: context.tr('error_not_found'), icon: Icons.search_off),
    );

final routerProvider = Provider<GoRouter>((ref) {
  final session = ref.watch(sessionProvider.notifier);
  final router = GoRouter(
    initialLocation: Routes.dashboard,
    refreshListenable: session,
    redirect: (context, state) {
      final atLogin = state.matchedLocation == Routes.login;
      if (!session.isAuthenticated) return atLogin ? null : Routes.login;
      if (atLogin) return Routes.dashboard;
      final required = Routes.requiredFor(state.matchedLocation);
      if (required != null && !session.user!.role.canAny(required)) {
        return Routes.dashboard;
      }
      return null;
    },
    errorBuilder: (context, _) => _notFound(context),
    routes: [
      GoRoute(path: Routes.login, builder: (_, _) => const LoginScreen()),
      GoRoute(path: Routes.dashboard, builder: (_, _) => const DashboardScreen()),
      GoRoute(
        path: Routes.students,
        builder: (_, state) {
          final fee = FeeStatus.fromApi(state.uri.queryParameters['fee_status']);
          return StudentsListScreen(
            key: ValueKey(state.uri.toString()),
            initialFeeStatus: fee == FeeStatus.unknown ? null : fee,
          );
        },
        routes: [
          GoRoute(path: 'new', builder: (_, _) => const StudentFormScreen()),
          GoRoute(
            path: ':id',
            builder: (context, state) {
              final id = _id(state);
              return id == null ? _notFound(context) : StudentProfileScreen(studentId: id);
            },
            routes: [
              GoRoute(
                path: 'edit',
                builder: (context, state) {
                  final id = _id(state);
                  return id == null ? _notFound(context) : StudentFormScreen(studentId: id);
                },
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: Routes.imports,
        builder: (_, _) => const ImportsScreen(),
        routes: [
          GoRoute(
            path: 'preview',
            builder: (_, state) => ImportPreviewScreen(
                preview: state.extra is ImportPreview ? state.extra as ImportPreview : null),
          ),
        ],
      ),
      GoRoute(
        path: Routes.feePlans,
        builder: (_, _) => const FeePlansScreen(),
        routes: [
          GoRoute(path: 'new', builder: (_, _) => const FeePlanFormScreen()),
          GoRoute(
            path: ':id',
            builder: (context, state) {
              final id = _id(state);
              if (id == null) return _notFound(context);
              return FeePlanDetailScreen(
                  planId: id, plan: state.extra is FeePlan ? state.extra as FeePlan : null);
            },
            routes: [
              GoRoute(
                path: 'edit',
                builder: (context, state) {
                  final id = _id(state);
                  if (id == null) return _notFound(context);
                  final plan = state.extra is FeePlan ? state.extra as FeePlan : null;
                  return plan == null
                      ? FeePlanDetailScreen(planId: id)
                      : FeePlanFormScreen(plan: plan);
                },
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: Routes.cards,
        builder: (_, _) => const CardsScreen(),
        routes: [
          GoRoute(
            path: 'register',
            builder: (_, state) => CardRegistrationScreen(
                studentId: int.tryParse(state.uri.queryParameters['student_id'] ?? '')),
          ),
        ],
      ),
      GoRoute(
        path: Routes.academics,
        builder: (_, _) => const AcademicsScreen(),
        routes: [
          GoRoute(
            path: 'groups/:id',
            builder: (context, state) {
              final id = _id(state);
              return id == null ? _notFound(context) : GroupDetailScreen(groupId: id);
            },
          ),
        ],
      ),
      GoRoute(
        path: Routes.attendance,
        builder: (_, _) => const AttendanceScreen(),
        routes: [
          GoRoute(
            path: 'sessions/:id',
            builder: (context, state) {
              final id = _id(state);
              return id == null ? _notFound(context) : SessionDetailScreen(sessionId: id);
            },
          ),
        ],
      ),
      GoRoute(path: Routes.devices, builder: (_, _) => const DevicesScreen()),
      GoRoute(
        path: Routes.exams,
        builder: (_, _) => const ExamsScreen(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (context, state) {
              final id = _id(state);
              if (id == null) return _notFound(context);
              return ExamDetailScreen(
                  examId: id, exam: state.extra is Exam ? state.extra as Exam : null);
            },
          ),
        ],
      ),
      GoRoute(path: Routes.alerts, builder: (_, _) => const AlertsScreen()),
      GoRoute(path: Routes.reports, builder: (_, _) => const ReportsScreen()),
      GoRoute(path: Routes.settings, builder: (_, _) => const SettingsScreen()),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
