import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_scaffold.dart';
import '../../../app/routes.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/network/paginated.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/state_views.dart';
import '../../cards/presentation/cards_providers.dart';
import '../data/student_models.dart';
import 'campus_calendar.dart';
import 'student_widgets.dart';
import 'students_providers.dart';

class StudentProfileScreen extends ConsumerWidget {
  const StudentProfileScreen({super.key, required this.studentId});
  final int studentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(studentDetailProvider(studentId));
    final canEdit = ref.watch(sessionProvider).can(Permission.editStudents);
    return DefaultTabController(
      length: 4,
      child: AppScaffold(
        showDrawer: false,
        title: value.valueOrNull?.fullName ?? context.tr('student_profile'),
        actions: [
          if (canEdit && value.hasValue)
            IconButton(
              tooltip: context.tr('edit'),
              icon: const Icon(Icons.edit_outlined),
              onPressed: () async {
                await context.push(Routes.editStudent(studentId));
                ref.invalidate(studentDetailProvider(studentId));
              },
            ),
        ],
        bottom: TabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            Tab(text: context.tr('tab_fees')),
            Tab(text: context.tr('tab_attendance')),
            Tab(text: context.tr('tab_card')),
            Tab(text: context.tr('tab_exams')),
          ],
        ),
        body: AsyncValueView(
          value: value,
          onRetry: () => ref.invalidate(studentDetailProvider(studentId)),
          data: (student) => Column(children: [
            _Header(student: student),
            const Divider(height: 1),
            Expanded(
              child: TabBarView(children: [
                _FeesTab(student: student),
                _AttendanceTab(student: student),
                _CardTab(student: student),
                _ExamsTab(studentId: student.id),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.student});
  final StudentDetail student;

  @override
  Widget build(BuildContext context) {
    final details = [
      student.level?.name,
      student.speciality?.label,
      student.group?.name,
    ].whereType<String>().join(' · ');
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(children: [
        StudentAvatar(name: student.fullName, photoUrl: student.photoUrl, radius: 32),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(student.fullName, style: Theme.of(context).textTheme.titleLarge),
            Text(student.matricule, key: const Key('profile_matricule')),
            if (details.isNotEmpty)
              Text(details, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 4, children: [
              if (student.fees != null) FeeStatusChip(student.fees!.feeStatus),
              if (!student.isActive)
                StatusChip(
                    label: context.tr('inactive'),
                    color: Theme.of(context).colorScheme.outline),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class _FeesTab extends ConsumerWidget {
  const _FeesTab({required this.student});
  final StudentDetail student;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fees = student.fees;
    final canPayments = ref.watch(sessionProvider).can(Permission.viewPayments);
    final scheme = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: () => ref.refresh(studentDetailProvider(student.id).future),
      child: ListView(padding: const EdgeInsets.all(16), children: [
        if (fees == null)
          Text(context.tr('no_fee_plan'))
        else ...[
          SectionCard(
            title: context.tr('fee_status'),
            trailing: FeeStatusChip(fees.feeStatus),
            child: Column(children: [
              InfoRow(context.tr('total_amount'), formatMoney(fees.totalAmount)),
              InfoRow(context.tr('amount_paid'), formatMoney(fees.amountPaid)),
              InfoRow(context.tr('amount_left'), formatMoney(fees.amountLeft)),
              InfoRow(context.tr('amount_due_now'), formatMoney(fees.amountDueNow)),
              InfoRow(context.tr('next_due_date'), formatDate(fees.nextDueDate)),
            ]),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: context.tr('installments'),
            child: Column(children: [
              for (final i in fees.installments)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: CircleAvatar(radius: 14, child: Text('${i.number}')),
                  title: Text(formatMoney(i.amount)),
                  subtitle: Text(context.tr('due_on', {'date': formatDate(i.dueDate)}) +
                      (i.isDue ? ' · ${context.tr('due_now')}' : '')),
                  trailing: StatusChip(
                    label: i.isCovered ? context.tr('paid') : context.tr('unpaid'),
                    color: i.isCovered
                        ? scheme.ok
                        : (i.isDue ? scheme.notOk : scheme.outline),
                  ),
                ),
            ]),
          ),
        ],
        if (canPayments) ...[
          const SizedBox(height: 12),
          _PaymentsSection(studentId: student.id),
        ],
      ]),
    );
  }
}

class _PaymentsSection extends ConsumerStatefulWidget {
  const _PaymentsSection({required this.studentId});
  final int studentId;

  @override
  ConsumerState<_PaymentsSection> createState() => _PaymentsSectionState();
}

class _PaymentsSectionState extends ConsumerState<_PaymentsSection> {
  final _items = <Payment>[];
  Paginated<Payment>? _last;
  bool _loading = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await ref
          .read(studentsRepositoryProvider)
          .payments(widget.studentId, page: (_last?.page ?? 0) + 1);
      if (!mounted) return;
      setState(() {
        _items.addAll(page.items);
        _last = page;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => SectionCard(
        title: context.tr('payments_history'),
        child: Column(children: [
          if (_items.isEmpty && !_loading && _error == null)
            Text(context.tr('no_payments')),
          for (final p in _items)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: const Icon(Icons.receipt_long_outlined),
              title: Text(formatMoney(p.amount)),
              subtitle: Text('${formatDate(p.paymentDate)} · ${p.receiptNo}'),
            ),
          if (_loading) const Padding(
            padding: EdgeInsets.all(8),
            child: CircularProgressIndicator(),
          ),
          if (_error != null)
            TextButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh),
              label: Text(errorMessage(context, _error!)),
            ),
          if (!_loading && _error == null && (_last?.hasMore ?? false))
            TextButton(onPressed: _load, child: Text(context.tr('load_more'))),
        ]),
      );
}

class _AttendanceTab extends ConsumerWidget {
  const _AttendanceTab({required this.student});
  final StudentDetail student;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(studentAttendanceProvider(student.id));
    return RefreshIndicator(
      onRefresh: () => ref.refresh(studentAttendanceProvider(student.id).future),
      child: ListView(padding: const EdgeInsets.all(16), children: [
        SectionCard(
          title: context.tr('attendance_per_course'),
          child: value.when(
            loading: () => const LoadingView(),
            error: (e, _) => Text(errorMessage(context, e)),
            data: (list) => list.isEmpty
                ? Text(context.tr('no_attendance'))
                : Column(children: [
                    for (final a in list)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Expanded(child: Text(a.course.label)),
                            Text(formatPercent(a.attendancePct),
                                style: const TextStyle(fontWeight: FontWeight.bold)),
                          ]),
                          const SizedBox(height: 4),
                          LinearProgressIndicator(
                              value: (a.attendancePct / 100).clamp(0, 1)),
                          const SizedBox(height: 2),
                          Text(
                            context.tr('sessions_present_of', {
                              'present': a.sessionsPresent,
                              'held': a.sessionsHeld,
                            }),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ]),
                      ),
                  ]),
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: context.tr('campus_presence'),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.tr('manual_entries_month',
                {'count': student.manualEntriesThisMonth})),
            const SizedBox(height: 8),
            CampusCalendar(studentId: student.id),
          ]),
        ),
      ]),
    );
  }
}

class _CardTab extends ConsumerWidget {
  const _CardTab({required this.student});
  final StudentDetail student;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canManage = ref.watch(sessionProvider).can(Permission.manageCards);
    final history = ref.watch(studentCardsProvider(student.id));
    final card = student.activeCard;
    final scheme = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: () {
        ref.invalidate(studentCardsProvider(student.id));
        return ref.refresh(studentDetailProvider(student.id).future);
      },
      child: ListView(padding: const EdgeInsets.all(16), children: [
        SectionCard(
          title: context.tr('card_status'),
          trailing: card == null
              ? StatusChip(label: context.tr('no_active_card'), color: scheme.outline)
              : StatusChip(label: context.tr('card_active'), color: scheme.ok),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (card != null) ...[
              InfoRow(context.tr('card_uid'), card.cardUid),
              InfoRow(context.tr('registered_at'), formatDateTime(card.registeredAt)),
            ],
            if (canManage) ...[
              const SizedBox(height: 12),
              if (card != null)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: scheme.error),
                  onPressed: () async {
                    final done = await confirmAndDisableCard(context, ref,
                        card: card, studentName: student.fullName);
                    if (done) {
                      ref.invalidate(studentDetailProvider(student.id));
                      ref.invalidate(studentCardsProvider(student.id));
                    }
                  },
                  icon: const Icon(Icons.block),
                  label: Text(context.tr('card_disable')),
                ),
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                onPressed: () async {
                  await context.push('${Routes.cardRegistration}?student_id=${student.id}');
                  ref.invalidate(studentDetailProvider(student.id));
                  ref.invalidate(studentCardsProvider(student.id));
                },
                icon: const Icon(Icons.contactless_outlined),
                label: Text(context.tr('card_register_new')),
              ),
            ],
          ]),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: context.tr('card_history'),
          child: history.when(
            loading: () => const LoadingView(),
            error: (e, _) => Text(errorMessage(context, e)),
            data: (cards) => cards.isEmpty
                ? Text(context.tr('no_cards'))
                : Column(children: [
                    for (final c in cards)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        leading: Icon(c.isActive ? Icons.credit_card : Icons.credit_card_off,
                            color: c.isActive ? scheme.ok : scheme.outline),
                        title: Text(c.cardUid),
                        subtitle: Text([
                          context.tr('registered_on', {'date': formatDate(c.registeredAt)}),
                          if (c.disabledAt != null)
                            context.tr('disabled_on', {
                              'date': formatDate(c.disabledAt),
                              'reason': c.disabledReason ?? '-',
                            }),
                        ].join('\n')),
                        trailing: StatusChip(
                          label: c.isActive ? context.tr('card_active') : context.tr('card_disabled'),
                          color: c.isActive ? scheme.ok : scheme.outline,
                        ),
                      ),
                  ]),
          ),
        ),
      ]),
    );
  }
}

class _ExamsTab extends ConsumerWidget {
  const _ExamsTab({required this.studentId});
  final int studentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(studentExamEligibilityProvider(studentId));
    return RefreshIndicator(
      onRefresh: () => ref.refresh(studentExamEligibilityProvider(studentId).future),
      child: AsyncValueView(
        value: value,
        onRetry: () => ref.invalidate(studentExamEligibilityProvider(studentId)),
        data: (list) => list.isEmpty
            ? EmptyView(message: context.tr('no_exams'))
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, i) => _EligibilityCard(item: list[i]),
              ),
      ),
    );
  }
}

class _EligibilityCard extends StatelessWidget {
  const _EligibilityCard({required this.item});
  final ExamEligibility item;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text(item.course.label,
                  style: Theme.of(context).textTheme.titleSmall),
            ),
            OkChip(
              ok: item.isEligible,
              okLabel: context.tr('eligible'),
              notOkLabel: context.tr('not_eligible'),
            ),
          ]),
          const SizedBox(height: 4),
          Text(context.tr('exam_on', {'date': formatDate(item.examDate)})),
          const SizedBox(height: 4),
          Wrap(spacing: 12, children: [
            _Check(ok: item.feesOk, label: context.tr('fees')),
            _Check(
              ok: item.attendanceOk,
              label: '${context.tr('attendance')} ${formatPercent(item.attendancePct)}',
            ),
          ]),
          if (item.reason != null && item.reason!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('${context.tr('reason')}: ${item.reason}',
                style: TextStyle(color: item.isEligible ? null : scheme.error)),
          ],
          if (item.override != null) ...[
            const SizedBox(height: 4),
            StatusChip(
              label: context.tr('override_applied'),
              color: scheme.warning,
              icon: Icons.verified_user_outlined,
            ),
          ],
        ]),
      ),
    );
  }
}

class _Check extends StatelessWidget {
  const _Check({required this.ok, required this.label});
  final bool ok;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(ok ? Icons.check : Icons.close,
          size: 16, color: ok ? scheme.ok : scheme.notOk),
      const SizedBox(width: 4),
      Text(label),
    ]);
  }
}
