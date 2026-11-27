import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_scaffold.dart';
import '../../../app/routes.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/form_fields.dart';
import '../../../core/widgets/paged_list_view.dart';
import '../../../core/widgets/state_views.dart';
import '../../academics/presentation/academics_providers.dart';
import '../data/attendance_models.dart';
import '../data/attendance_repositories.dart';
import '../domain/attendance_repository.dart';

final attendanceRepositoryProvider = Provider<AttendanceRepository>((ref) {
  if (ref.watch(appConfigProvider).useMock) {
    return AttendanceMockRepository(ref.watch(mockDbProvider));
  }
  return AttendanceApiRepository(ref.watch(apiClientProvider));
});

final sessionDetailProvider = FutureProvider.autoDispose
    .family<AttendanceSessionDetail, int>(
        (ref, id) => ref.watch(attendanceRepositoryProvider).session(id));

class AttendanceScreen extends ConsumerStatefulWidget {
  const AttendanceScreen({super.key});

  @override
  ConsumerState<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends ConsumerState<AttendanceScreen> {
  int? _groupId;
  int? _courseId;
  int? _lecturerId;
  DateTimeRange? _range;

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(attendanceRepositoryProvider);
    final groups = ref.watch(groupsLookupProvider).valueOrNull ?? const [];
    final courses = ref.watch(coursesLookupProvider).valueOrNull ?? const [];
    final lecturers = ref.watch(lecturersLookupProvider).valueOrNull ?? const [];
    final filters = SessionFilters(
      groupId: _groupId,
      courseId: _courseId,
      from: _range?.start,
      to: _range?.end,
    );
    return DefaultTabController(
      length: 2,
      child: AppScaffold(
        title: context.tr('nav_attendance'),
        bottom: TabBar(tabs: [
          Tab(text: context.tr('sessions')),
          Tab(text: context.tr('lecturer_absences')),
        ]),
        body: TabBarView(children: [
          Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Row(children: [
                Expanded(
                  child: SelectField(
                    label: context.tr('group'),
                    items: groups,
                    value: _groupId,
                    itemValue: (g) => g.id,
                    itemLabel: (g) => g.name,
                    allowAll: true,
                    onChanged: (g) => setState(() => _groupId = g?.id),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SelectField(
                    label: context.tr('course'),
                    items: courses,
                    value: _courseId,
                    itemValue: (c) => c.id,
                    itemLabel: (c) => c.code,
                    allowAll: true,
                    onChanged: (c) => setState(() => _courseId = c?.id),
                  ),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: DateRangeButton(
                  value: _range,
                  onChanged: (r) => setState(() => _range = r),
                ),
              ),
            ),
            Expanded(
              child: PagedListView<AttendanceSession>(
                key: ValueKey(filters),
                fetch: (page) => repo.sessions(filters, page: page),
                emptyMessage: context.tr('no_sessions'),
                itemBuilder: (context, s) => SessionTile(session: s),
              ),
            ),
          ]),
          Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Row(children: [
                Expanded(
                  child: SelectField(
                    label: context.tr('lecturer'),
                    items: lecturers,
                    value: _lecturerId,
                    itemValue: (l) => l.id,
                    itemLabel: (l) => l.fullName,
                    allowAll: true,
                    onChanged: (l) => setState(() => _lecturerId = l?.id),
                  ),
                ),
                const SizedBox(width: 8),
                DateRangeButton(
                  value: _range,
                  onChanged: (r) => setState(() => _range = r),
                ),
              ]),
            ),
            Expanded(
              child: PagedListView<AttendanceSession>(
                key: ValueKey(('absences', _lecturerId, _range)),
                fetch: (page) => repo.lecturerAbsences(
                    lecturerId: _lecturerId, from: _range?.start, to: _range?.end, page: page),
                emptyMessage: context.tr('no_lecturer_absences'),
                itemBuilder: (context, s) => SessionTile(session: s),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

class SessionTile extends StatelessWidget {
  const SessionTile({super.key, required this.session});
  final AttendanceSession session;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      onTap: () => context.push(Routes.attendanceSession(session.id)),
      title: Text('${formatDate(session.sessionDate)} · ${session.course?.code ?? '-'}'),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${session.group?.name ?? '-'} · ${session.lecturer?.fullName ?? '-'}'),
        const SizedBox(height: 4),
        Wrap(spacing: 6, runSpacing: 4, children: [
          if (session.lecturerAbsent)
            StatusChip(label: context.tr('lecturer_absent'), color: scheme.warning,
                icon: Icons.person_off_outlined)
          else ...[
            StatusChip(label: context.tr('present_count', {'count': session.presentCount}),
                color: scheme.ok),
            StatusChip(label: context.tr('absent_count', {'count': session.absentCount}),
                color: scheme.notOk),
            if (session.manualMarks > 0)
              StatusChip(label: context.tr('manual_count', {'count': session.manualMarks}),
                  color: scheme.tertiary, icon: Icons.edit_note),
          ],
          StatusChip(
            label: session.isConfirmed ? context.tr('confirmed') : context.tr('not_confirmed'),
            color: session.isConfirmed ? scheme.primary : scheme.outline,
          ),
        ]),
      ]),
      isThreeLine: true,
      trailing: const Icon(Icons.chevron_right),
    );
  }
}

class SessionDetailScreen extends ConsumerStatefulWidget {
  const SessionDetailScreen({super.key, required this.sessionId});
  final int sessionId;

  @override
  ConsumerState<SessionDetailScreen> createState() => _SessionDetailScreenState();
}

class _SessionDetailScreenState extends ConsumerState<SessionDetailScreen> {
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(sessionDetailProvider(widget.sessionId));
    final scheme = Theme.of(context).colorScheme;
    return AppScaffold(
      title: context.tr('session_detail'),
      showDrawer: false,
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(sessionDetailProvider(widget.sessionId).future),
        child: AsyncValueView(
          value: value,
          onRetry: () => ref.invalidate(sessionDetailProvider(widget.sessionId)),
          data: (detail) {
            final s = detail.session;
            final records = detail.records.where((r) => switch (_filter) {
                  'present' => r.isPresent,
                  'absent' => !r.isPresent,
                  'manual' => r.isManual,
                  _ => true,
                }).toList()
              ..sort((a, b) => a.student.fullName.compareTo(b.student.fullName));
            return ListView(padding: const EdgeInsets.all(16), children: [
              SectionCard(
                title: s.course?.label ?? '-',
                child: Column(children: [
                  InfoRow(context.tr('date'), formatDate(s.sessionDate)),
                  InfoRow(context.tr('group'), s.group?.name ?? '-'),
                  InfoRow(context.tr('lecturer'), s.lecturer?.fullName ?? '-'),
                  InfoRow(context.tr('opened_by'),
                      s.openedByRole == null ? '-' : context.tr('role_${s.openedByRole}')),
                  InfoRow(context.tr('status'),
                      s.isConfirmed ? context.tr('confirmed') : context.tr('not_confirmed')),
                  if (s.lecturerAbsent)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(context.tr('lecturer_absent_note'),
                          style: TextStyle(color: scheme.warning)),
                    ),
                ]),
              ),
              const SizedBox(height: 12),
              Wrap(spacing: 8, children: [
                for (final f in ['all', 'present', 'absent', 'manual'])
                  ChoiceChip(
                    label: Text(context.tr('filter_$f')),
                    selected: _filter == f,
                    onSelected: (_) => setState(() => _filter = f),
                  ),
              ]),
              const SizedBox(height: 8),
              if (records.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(child: Text(context.tr('no_records'))),
                ),
              for (final r in records)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(r.isPresent ? Icons.check_circle : Icons.cancel,
                      color: r.isPresent ? scheme.ok : scheme.notOk),
                  title: Text(r.student.fullName),
                  subtitle: Text([
                    r.student.matricule,
                    if (r.markedAt != null) formatTime(r.markedAt),
                  ].join(' · ')),
                  trailing: r.isManual
                      ? StatusChip(
                          label: context.tr('manual_mark'),
                          color: scheme.tertiary,
                          icon: Icons.edit_note)
                      : null,
                ),
            ]);
          },
        ),
      ),
    );
  }
}
