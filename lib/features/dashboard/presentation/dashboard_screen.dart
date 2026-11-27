import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_scaffold.dart';
import '../../../app/routes.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/state_views.dart';
import '../data/dashboard_api_repository.dart';
import '../data/dashboard_mock_repository.dart';
import '../data/dashboard_models.dart';
import '../domain/dashboard_repository.dart';

final dashboardRepositoryProvider = Provider<DashboardRepository>((ref) {
  if (ref.watch(appConfigProvider).useMock) {
    return DashboardMockRepository(ref.watch(mockDbProvider));
  }
  return DashboardApiRepository(
      ref.watch(apiClientProvider), ref.watch(cacheStoreProvider));
});

final dashboardProvider = FutureProvider.autoDispose<DashboardSummary>(
    (ref) => ref.watch(dashboardRepositoryProvider).fetch());

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(dashboardProvider);
    Future<void> refresh() => ref.refresh(dashboardProvider.future);
    return AppScaffold(
      title: context.tr('nav_dashboard'),
      actions: [
        IconButton(
          tooltip: context.tr('refresh'),
          icon: const Icon(Icons.refresh),
          onPressed: () => ref.invalidate(dashboardProvider),
        ),
      ],
      body: RefreshIndicator(
        onRefresh: refresh,
        child: AsyncValueView(
          value: value,
          onRetry: () => ref.invalidate(dashboardProvider),
          data: (d) => _DashboardBody(summary: d),
        ),
      ),
    );
  }
}

class _DashboardBody extends ConsumerWidget {
  const _DashboardBody({required this.summary});
  final DashboardSummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final scheme = Theme.of(context).colorScheme;
    final canStudents = session.can(Permission.viewStudents);
    final canAlerts = session.can(Permission.viewAlerts);
    final canAttendance = session.can(Permission.viewAttendance);
    final canDevices = session.can(Permission.viewDevices);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (summary.cachedAt != null) CachedDataBanner(summary.cachedAt!),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text(
            context.tr('dashboard_today', {'date': formatDate(summary.date)}),
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        GridView.count(
          crossAxisCount: MediaQuery.sizeOf(context).width > 600 ? 3 : 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.05,
          children: [
            StatTile(
              label: context.tr('students_ok'),
              value: '${summary.studentsOk}',
              subtitle: context.tr('of_total', {'total': summary.studentsTotal}),
              icon: Icons.check_circle_outline,
              color: scheme.ok,
              onTap: canStudents
                  ? () => context.go('${Routes.students}?fee_status=OK')
                  : null,
            ),
            StatTile(
              label: context.tr('students_not_ok'),
              value: '${summary.studentsNotOk}',
              subtitle: context.tr('of_total', {'total': summary.studentsTotal}),
              icon: Icons.highlight_off,
              color: scheme.notOk,
              onTap: canStudents
                  ? () => context.go('${Routes.students}?fee_status=NOT_OK')
                  : null,
            ),
            StatTile(
              label: context.tr('campus_entries_today'),
              value: '${summary.campusEntriesToday}',
              subtitle: context.tr('manual_entries_count',
                  {'count': summary.manualEntriesToday}),
              icon: Icons.door_front_door_outlined,
            ),
            StatTile(
              label: context.tr('attendance_sessions_today'),
              value: '${summary.attendanceSessionsToday}',
              icon: Icons.fact_check_outlined,
              onTap: canAttendance ? () => context.go(Routes.attendance) : null,
            ),
            StatTile(
              label: context.tr('open_alerts'),
              value: '${summary.openAlerts}',
              icon: Icons.notification_important_outlined,
              color: summary.openAlerts > 0 ? scheme.warning : null,
              onTap: canAlerts ? () => context.go(Routes.alerts) : null,
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
          child: Text(context.tr('devices_last_sync'),
              style: Theme.of(context).textTheme.titleMedium),
        ),
        if (summary.devices.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(context.tr('empty_default')),
          ),
        for (final d in summary.devices)
          ListTile(
            leading: OnlineDot(online: d.isOnline),
            title: Text(d.deviceCode),
            subtitle: Text(context.tr('device_type_${d.deviceType}')),
            trailing: Text(formatDateTime(d.lastSyncAt)),
            onTap: canDevices ? () => context.go(Routes.devices) : null,
          ),
      ],
    );
  }
}
