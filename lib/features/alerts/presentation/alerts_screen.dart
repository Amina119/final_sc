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
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/paged_list_view.dart';
import '../data/alert_models.dart';
import '../data/alerts_repositories.dart';
import '../domain/alerts_repository.dart';

final alertsRepositoryProvider = Provider<AlertsRepository>((ref) {
  if (ref.watch(appConfigProvider).useMock) {
    return AlertsMockRepository(ref.watch(mockDbProvider));
  }
  return AlertsApiRepository(ref.watch(apiClientProvider));
});

class AlertsScreen extends ConsumerStatefulWidget {
  const AlertsScreen({super.key});

  @override
  ConsumerState<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends ConsumerState<AlertsScreen> {
  bool _open = true;
  AlertType? _type;
  int _reload = 0;

  Future<void> _review(AdminAlert alert) async {
    try {
      await ref.read(alertsRepositoryProvider).review(alert.id);
      if (!mounted) return;
      showSnack(context, context.tr('alert_reviewed_done'));
      setState(() => _reload++);
    } catch (e) {
      if (mounted) showErrorSnack(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(alertsRepositoryProvider);
    final canStudents = ref.watch(sessionProvider).can(Permission.viewStudents);
    return AppScaffold(
      title: context.tr('nav_alerts'),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: true, label: Text(context.tr('alerts_open'))),
              ButtonSegment(value: false, label: Text(context.tr('alerts_reviewed'))),
            ],
            selected: {_open},
            onSelectionChanged: (s) => setState(() => _open = s.first),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            for (final t in [null, ...AlertType.values.where((t) => t != AlertType.unknown)])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(t == null ? context.tr('all') : context.tr('alert_${t.apiValue}')),
                  selected: _type == t,
                  onSelected: (_) => setState(() => _type = t),
                ),
              ),
          ]),
        ),
        Expanded(
          child: PagedListView<AdminAlert>(
            key: ValueKey((_open, _type, _reload)),
            fetch: (page) => repo.list(open: _open, type: _type, page: page),
            emptyMessage: _open ? context.tr('no_open_alerts') : context.tr('no_alerts'),
            emptyIcon: Icons.verified_outlined,
            separated: false,
            itemBuilder: (context, a) => _AlertTile(
              alert: a,
              onReview: a.isOpen ? () => _review(a) : null,
              onOpenStudent: canStudents && a.student != null
                  ? () => context.push(Routes.student(a.student!.id))
                  : null,
            ),
          ),
        ),
      ]),
    );
  }
}

class _AlertTile extends StatelessWidget {
  const _AlertTile({required this.alert, this.onReview, this.onOpenStudent});
  final AdminAlert alert;
  final VoidCallback? onReview;
  final VoidCallback? onOpenStudent;

  IconData get _icon => switch (alert.alertType) {
        AlertType.doubleGateScan => Icons.door_sliding_outlined,
        AlertType.twoClassesSameTime => Icons.call_split,
        AlertType.manualEntryLimit => Icons.keyboard_alt_outlined,
        AlertType.unknown => Icons.warning_amber,
      };

  /// Readable `key: value` lines; date-times shown as DD/MM/YYYY HH:mm.
  static String _value(Object? v) {
    if (v is String) {
      final date = DateTime.tryParse(v);
      if (date != null && v.contains('T')) return formatDateTime(date);
    }
    if (v is List) return v.join(', ');
    return '$v';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(_icon, color: alert.isOpen ? scheme.warning : scheme.outline),
              const SizedBox(width: 8),
              Expanded(
                child: Text(context.tr('alert_${alert.alertType.apiValue}'),
                    style: Theme.of(context).textTheme.titleSmall),
              ),
              Text(formatDateTime(alert.createdAt),
                  style: Theme.of(context).textTheme.bodySmall),
            ]),
            const SizedBox(height: 6),
            if (alert.student != null)
              InkWell(
                onTap: onOpenStudent,
                child: Text('${alert.student!.fullName} · ${alert.student!.matricule}',
                    style: TextStyle(
                        color: onOpenStudent == null ? null : scheme.primary,
                        fontWeight: FontWeight.w500)),
              ),
            if (alert.cardUid != null) Text('${context.tr('card_uid')}: ${alert.cardUid}'),
            for (final e in alert.details.entries)
              Text('${e.key}: ${_value(e.value)}', style: Theme.of(context).textTheme.bodySmall),
            if (!alert.isOpen)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(context.tr('reviewed_on', {'date': formatDateTime(alert.reviewedAt)}),
                    style: TextStyle(color: scheme.outline)),
              ),
            if (onReview != null)
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonalIcon(
                  onPressed: onReview,
                  icon: const Icon(Icons.done),
                  label: Text(context.tr('alert_mark_reviewed')),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}
