import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/auth/admin_user.dart';
import '../core/auth/permissions.dart';
import '../core/l10n/app_localizations.dart';
import '../core/providers.dart';
import '../core/widgets/common.dart';
import '../core/widgets/dialogs.dart';
import '../features/auth/presentation/auth_controller.dart';
import 'routes.dart';

/// Standard page: app bar, role-filtered navigation drawer, offline banner.
class AppScaffold extends StatelessWidget {
  const AppScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions,
    this.floatingActionButton,
    this.bottom,
    this.showDrawer = true,
    this.bottomNavigationBar,
  });

  final String title;
  final Widget body;
  final List<Widget>? actions;
  final Widget? floatingActionButton;
  final PreferredSizeWidget? bottom;
  final bool showDrawer;
  final Widget? bottomNavigationBar;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title), actions: actions, bottom: bottom),
        drawer: showDrawer ? const AppDrawer() : null,
        floatingActionButton: floatingActionButton,
        bottomNavigationBar: bottomNavigationBar,
        body: Column(children: [
          const OfflineBanner(),
          Expanded(child: body),
        ]),
      );
}

class _NavItem {
  const _NavItem(this.labelKey, this.icon, this.route, [this.permissions]);
  final String labelKey;
  final IconData icon;
  final String route;
  final List<Permission>? permissions;
}

const _items = [
  _NavItem('nav_dashboard', Icons.dashboard_outlined, Routes.dashboard),
  _NavItem('nav_students', Icons.school_outlined, Routes.students, [Permission.viewStudents]),
  _NavItem('nav_imports', Icons.upload_file, Routes.imports, [Permission.viewImports]),
  _NavItem('nav_fee_plans', Icons.request_quote_outlined, Routes.feePlans, [Permission.manageFeePlans]),
  _NavItem('nav_cards', Icons.contactless_outlined, Routes.cards, [Permission.manageCards]),
  _NavItem('nav_academics', Icons.menu_book_outlined, Routes.academics, [Permission.viewAcademics]),
  _NavItem('nav_attendance', Icons.fact_check_outlined, Routes.attendance, [Permission.viewAttendance]),
  _NavItem('nav_devices', Icons.router_outlined, Routes.devices, [Permission.viewDevices]),
  _NavItem('nav_exams', Icons.assignment_outlined, Routes.exams, [Permission.viewExams]),
  _NavItem('nav_alerts', Icons.notification_important_outlined, Routes.alerts, [Permission.viewAlerts]),
  _NavItem('nav_reports', Icons.summarize_outlined, Routes.reports, Routes.reportPermissions),
  _NavItem('nav_settings', Icons.settings_outlined, Routes.settings),
];

String roleLabel(BuildContext context, AdminRole role) => switch (role) {
      AdminRole.superAdmin => context.tr('role_super_admin'),
      AdminRole.finance => context.tr('role_finance'),
      AdminRole.academic => context.tr('role_academic'),
    };

class AppDrawer extends ConsumerWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).user;
    final location = GoRouterState.of(context).matchedLocation;
    final visible = _items.where((i) =>
        i.permissions == null ||
        (user != null && user.role.canAny(i.permissions!)));
    return NavigationDrawer(
      selectedIndex: () {
        final list = visible.toList();
        final index = list.lastIndexWhere((i) =>
            i.route == location ||
            (i.route != Routes.dashboard && location.startsWith(i.route)));
        return index < 0 ? null : index;
      }(),
      onDestinationSelected: (index) {
        Navigator.pop(context);
        context.go(visible.elementAt(index).route);
      },
      children: [
        if (user != null)
          UserAccountsDrawerHeader(
            accountName: Text(user.fullName),
            accountEmail: Text('${user.email} · ${roleLabel(context, user.role)}'),
            currentAccountPicture: CircleAvatar(
              child: Text(user.fullName.isEmpty ? '?' : user.fullName[0]),
            ),
          ),
        for (final item in visible)
          NavigationDrawerDestination(
            icon: Icon(item.icon),
            label: Text(context.tr(item.labelKey)),
          ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: ListTile(
            leading: const Icon(Icons.logout),
            title: Text(context.tr('logout')),
            onTap: () async {
              final confirmed = await showConfirmDialog(
                context,
                title: context.tr('logout'),
                message: context.tr('logout_confirm'),
              );
              if (confirmed) await ref.read(authControllerProvider).logout();
            },
          ),
        ),
      ],
    );
  }
}
