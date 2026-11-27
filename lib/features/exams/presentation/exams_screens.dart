import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_scaffold.dart';
import '../../../app/routes.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/form_fields.dart';
import '../../../core/widgets/paged_list_view.dart';
import '../../../core/widgets/state_views.dart';
import '../../academics/presentation/academics_providers.dart';
import '../../devices/presentation/devices_providers.dart';
import '../data/exam_models.dart';
import '../data/exams_repositories.dart';
import '../domain/exams_repository.dart';

final examsRepositoryProvider = Provider<ExamsRepository>((ref) {
  if (ref.watch(appConfigProvider).useMock) {
    return ExamsMockRepository(ref.watch(mockDbProvider));
  }
  return ExamsApiRepository(ref.watch(apiClientProvider));
});

class ExamsScreen extends ConsumerStatefulWidget {
  const ExamsScreen({super.key});

  @override
  ConsumerState<ExamsScreen> createState() => _ExamsScreenState();
}

class _ExamsScreenState extends ConsumerState<ExamsScreen> {
  int? _courseId;
  DateTimeRange? _range;
  int _reload = 0;

  /// Asks every device currently in exam mode to sync now.
  Future<void> _examMorningSync() async {
    final ok = await showConfirmDialog(
      context,
      title: context.tr('exam_morning_sync'),
      message: context.tr('exam_morning_sync_confirm'),
    );
    if (!ok || !mounted) return;
    try {
      final devices = await ref.read(devicesRepositoryProvider).list();
      final ids = [for (final d in devices) if (d.isActive && d.mode == 'exam') d.id];
      if (!mounted) return;
      if (ids.isEmpty) {
        showSnack(context, context.tr('no_exam_devices'));
        return;
      }
      final result = await ref.read(devicesRepositoryProvider).syncNow(deviceIds: ids);
      if (mounted) {
        showSnack(context, context.tr('sync_requested', {'count': result.requested}));
      }
    } catch (e) {
      if (mounted) showErrorSnack(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final courses = ref.watch(coursesLookupProvider).valueOrNull ?? const [];
    final repo = ref.watch(examsRepositoryProvider);
    return AppScaffold(
      title: context.tr('nav_exams'),
      actions: [
        if (session.can(Permission.syncDevices))
          IconButton(
            tooltip: context.tr('exam_morning_sync'),
            icon: const Icon(Icons.wb_twilight),
            onPressed: _examMorningSync,
          ),
      ],
      floatingActionButton: session.can(Permission.createExams)
          ? FloatingActionButton.extended(
              onPressed: () async {
                final saved = await showDialog<bool>(
                    context: context, builder: (_) => const _ExamFormDialog());
                if (saved == true) setState(() => _reload++);
              },
              icon: const Icon(Icons.add),
              label: Text(context.tr('exam_new')),
            )
          : null,
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: Row(children: [
            Expanded(
              child: SelectField(
                label: context.tr('course'),
                items: courses,
                value: _courseId,
                itemValue: (c) => c.id,
                itemLabel: (c) => c.label,
                allowAll: true,
                onChanged: (c) => setState(() => _courseId = c?.id),
              ),
            ),
            const SizedBox(width: 8),
            DateRangeButton(value: _range, onChanged: (r) => setState(() => _range = r)),
          ]),
        ),
        Expanded(
          child: PagedListView<Exam>(
            key: ValueKey((_courseId, _range, _reload)),
            fetch: (page) => repo.list(
                courseId: _courseId, from: _range?.start, to: _range?.end, page: page),
            emptyMessage: context.tr('no_exams'),
            itemBuilder: (context, e) => ListTile(
              leading: const Icon(Icons.assignment_outlined),
              title: Text(e.course.label),
              subtitle: Text([
                formatDate(e.examDate),
                e.hall,
                e.device?.deviceCode ?? '-',
              ].join(' · ')),
              trailing: Text(
                context.tr('scanned_eligible', {
                  'scanned': e.scannedCount,
                  'eligible': e.eligibleCount,
                }),
                textAlign: TextAlign.end,
              ),
              onTap: () async {
                await context.push(Routes.exam(e.id), extra: e);
                if (mounted) setState(() => _reload++);
              },
            ),
          ),
        ),
      ]),
    );
  }
}

class _ExamFormDialog extends ConsumerStatefulWidget {
  const _ExamFormDialog();

  @override
  ConsumerState<_ExamFormDialog> createState() => _ExamFormDialogState();
}

class _ExamFormDialogState extends ConsumerState<_ExamFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _hall = TextEditingController();
  int? _courseId;
  int? _deviceId;
  DateTime? _date;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _hall.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(examsRepositoryProvider).create(ExamInput(
            courseId: _courseId!,
            examDate: _date!,
            hall: _hall.text.trim(),
            deviceId: _deviceId,
          ));
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = errorMessage(context, e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final courses = ref.watch(coursesLookupProvider).valueOrNull ?? const [];
    final devices = (ref.watch(devicesProvider).valueOrNull ?? const [])
        .where((d) => d.isActive && d.availableModes.contains('exam'))
        .toList();
    final today = DateTime.now();
    return AlertDialog(
      title: Text(context.tr('exam_new')),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SelectField(
              label: context.tr('course'),
              items: courses,
              value: _courseId,
              itemValue: (c) => c.id,
              itemLabel: (c) => c.label,
              required: true,
              onChanged: (c) => setState(() => _courseId = c?.id),
            ),
            const SizedBox(height: 12),
            DateField(
              label: context.tr('exam_date'),
              value: _date,
              required: true,
              firstDate: DateTime(today.year, today.month, today.day),
              onChanged: (d) => setState(() => _date = d),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _hall,
              decoration: InputDecoration(labelText: context.tr('hall')),
              validator: (v) =>
                  v == null || v.trim().isEmpty ? context.tr('field_required') : null,
            ),
            const SizedBox(height: 12),
            SelectField(
              label: context.tr('device'),
              items: devices,
              value: _deviceId,
              itemValue: (d) => d.id,
              itemLabel: (d) => d.deviceCode,
              required: true,
              onChanged: (d) => setState(() => _deviceId = d?.id),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('cancel'))),
        FilledButton(onPressed: _saving ? null : _save, child: Text(context.tr('save'))),
      ],
    );
  }
}

class ExamDetailScreen extends ConsumerStatefulWidget {
  const ExamDetailScreen({super.key, required this.examId, this.exam});
  final int examId;
  final Exam? exam;

  @override
  ConsumerState<ExamDetailScreen> createState() => _ExamDetailScreenState();
}

class _ExamDetailScreenState extends ConsumerState<ExamDetailScreen> {
  int _reload = 0;

  Future<void> _sync() async {
    try {
      await ref.read(examsRepositoryProvider).sync(widget.examId);
      if (mounted) showSnack(context, context.tr('sync_requested_one'));
    } catch (e) {
      if (mounted) showErrorSnack(context, e);
    }
  }

  Future<void> _override(ExamScan scan) async {
    final reason = await showReasonDialog(
      context,
      title: context.tr('override_title'),
      message: context.tr('override_message', {
        'name': scan.student.fullName,
        'reason': scan.reason ?? '-',
      }),
      label: context.tr('override_reason'),
      confirmLabel: context.tr('continue'),
    );
    if (reason == null || !mounted) return;
    final ok = await showConfirmDialog(
      context,
      title: context.tr('override_title'),
      message: context.tr('override_confirm', {'name': scan.student.fullName, 'reason': reason}),
      confirmLabel: context.tr('override_apply'),
      destructive: true,
    );
    if (!ok || !mounted) return;
    try {
      final repo = ref.read(examsRepositoryProvider);
      final result = await repo.overrideResult(widget.examId, studentId: scan.student.id, reason: reason);
      // The device needs the override before the student scans again.
      await repo.sync(widget.examId);
      if (!mounted) return;
      showSnack(context, context.tr('override_done', {
        'by': result.approvedBy?.fullName ?? '-',
      }));
      setState(() => _reload++);
    } catch (e) {
      if (mounted) showErrorSnack(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final exam = widget.exam;
    final scheme = Theme.of(context).colorScheme;
    final canOverride = session.can(Permission.overrideExams);
    return AppScaffold(
      title: exam?.course.code ?? context.tr('exam_number', {'id': widget.examId}),
      showDrawer: false,
      actions: [
        if (session.can(Permission.syncExams))
          IconButton(
            tooltip: context.tr('exam_sync_device'),
            icon: const Icon(Icons.sync),
            onPressed: _sync,
          ),
      ],
      body: Column(children: [
        if (exam != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: SectionCard(
              title: exam.course.label,
              child: Column(children: [
                InfoRow(context.tr('exam_date'), formatDate(exam.examDate)),
                InfoRow(context.tr('hall'), exam.hall),
                InfoRow(context.tr('device'), exam.device?.deviceCode ?? '-'),
              ]),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(context.tr('exam_attendance_list'),
                style: Theme.of(context).textTheme.titleMedium),
          ),
        ),
        Expanded(
          child: PagedListView<ExamScan>(
            key: ValueKey(_reload),
            fetch: (page) =>
                ref.read(examsRepositoryProvider).scans(widget.examId, page: page),
            emptyMessage: context.tr('no_scans'),
            itemBuilder: (context, s) => ListTile(
              title: Text(s.student.fullName),
              subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${s.student.matricule} · ${formatTime(s.scannedAt)}'),
                if (s.reason != null && s.reason!.isNotEmpty)
                  Text('${context.tr('reason')}: ${s.reason}',
                      style: TextStyle(color: s.isEligible ? null : scheme.error)),
                if (s.overrideApplied)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: StatusChip(
                        label: context.tr('override_applied'),
                        color: scheme.warning,
                        icon: Icons.verified_user_outlined),
                  ),
              ]),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  OkChip(
                    ok: s.isEligible,
                    okLabel: context.tr('eligible'),
                    notOkLabel: context.tr('not_eligible'),
                  ),
                  if (canOverride && !s.isEligible && !s.overrideApplied)
                    TextButton(
                      onPressed: () => _override(s),
                      child: Text(context.tr('override')),
                    ),
                ],
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
