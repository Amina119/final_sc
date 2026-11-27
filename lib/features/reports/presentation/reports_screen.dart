import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_scaffold.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/providers.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/file_actions.dart';
import '../../../core/widgets/form_fields.dart';
import '../../academics/presentation/academics_providers.dart';
import '../../exams/data/exam_models.dart';
import '../../exams/presentation/exams_screens.dart';
import '../../reference/presentation/reference_providers.dart';
import '../data/report_models.dart';
import '../data/reports_repositories.dart';
import '../domain/reports_repository.dart';

final reportsRepositoryProvider = Provider<ReportsRepository>((ref) {
  if (ref.watch(appConfigProvider).useMock) {
    return ReportsMockRepository(ref.watch(mockDbProvider));
  }
  return ReportsApiRepository(ref.watch(apiClientProvider));
});

final _examsLookupProvider = FutureProvider.autoDispose<List<Exam>>(
    (ref) async => (await ref.watch(examsRepositoryProvider).list(perPage: 100)).items);

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  ReportType? _type;
  ReportFormat _format = ReportFormat.xlsx;
  int? _levelId;
  int? _groupId;
  int? _courseId;
  int? _examId;
  DateTimeRange? _range;
  final _threshold = TextEditingController(text: '75');
  bool _busy = false;

  @override
  void dispose() {
    _threshold.dispose();
    super.dispose();
  }

  Future<void> _generate(ReportType type) async {
    setState(() => _busy = true);
    try {
      final file = await ref.read(reportsRepositoryProvider).download(ReportQuery(
            type: type,
            format: _format,
            levelId: _levelId,
            groupId: _groupId,
            courseId: type == ReportType.overdueFees ? null : _courseId,
            examId: type == ReportType.examList ? _examId : null,
            from: _range?.start,
            to: _range?.end,
            threshold: int.tryParse(_threshold.text),
          ));
      if (mounted) await offerFileActions(context, file);
    } catch (e) {
      if (mounted) showErrorSnack(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final allowed = ReportType.values.where((t) => session.can(t.permission)).toList();
    final type = _type != null && allowed.contains(_type) ? _type! : allowed.firstOrNull;
    final levels = ref.watch(levelsProvider).valueOrNull ?? const [];
    final groups = ref.watch(groupsLookupProvider).valueOrNull ?? const [];
    final courses = ref.watch(coursesLookupProvider).valueOrNull ?? const [];
    final exams = type == ReportType.examList
        ? ref.watch(_examsLookupProvider).valueOrNull ?? const <Exam>[]
        : const <Exam>[];

    return AppScaffold(
      title: context.tr('nav_reports'),
      body: type == null
          ? const SizedBox.shrink()
          : ListView(padding: const EdgeInsets.all(16), children: [
              SelectField<ReportType>(
                label: context.tr('report_type'),
                items: allowed,
                value: type,
                itemLabel: (t) => context.tr('report_${t.name}'),
                required: true,
                onChanged: (t) => setState(() => _type = t),
              ),
              const SizedBox(height: 8),
              Text(context.tr('report_${type.name}_help'),
                  style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 16),
              SelectField(
                label: context.tr('level'),
                items: levels,
                value: _levelId,
                itemValue: (l) => l.id,
                itemLabel: (l) => l.name,
                allowAll: true,
                onChanged: (l) => setState(() => _levelId = l?.id),
              ),
              const SizedBox(height: 12),
              SelectField(
                label: context.tr('group'),
                items: groups,
                value: _groupId,
                itemValue: (g) => g.id,
                itemLabel: (g) => g.name,
                allowAll: true,
                onChanged: (g) => setState(() => _groupId = g?.id),
              ),
              if (type != ReportType.overdueFees) ...[
                const SizedBox(height: 12),
                SelectField(
                  label: context.tr('course'),
                  items: courses,
                  value: _courseId,
                  itemValue: (c) => c.id,
                  itemLabel: (c) => c.label,
                  allowAll: true,
                  onChanged: (c) => setState(() => _courseId = c?.id),
                ),
              ],
              if (type == ReportType.examList) ...[
                const SizedBox(height: 12),
                SelectField(
                  label: context.tr('exam'),
                  items: exams,
                  value: _examId,
                  itemValue: (e) => e.id,
                  itemLabel: (e) => '${e.course.code} · ${formatDate(e.examDate)}',
                  allowAll: true,
                  onChanged: (e) => setState(() => _examId = e?.id),
                ),
              ],
              if (type == ReportType.lowAttendance) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _threshold,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                      labelText: context.tr('threshold'), suffixText: '%'),
                ),
              ],
              const SizedBox(height: 12),
              Row(children: [
                Text('${context.tr('period')}: '),
                DateRangeButton(value: _range, onChanged: (r) => setState(() => _range = r)),
              ]),
              const SizedBox(height: 12),
              SegmentedButton<ReportFormat>(
                segments: const [
                  ButtonSegment(value: ReportFormat.xlsx, label: Text('Excel'),
                      icon: Icon(Icons.table_chart_outlined)),
                  ButtonSegment(value: ReportFormat.pdf, label: Text('PDF'),
                      icon: Icon(Icons.picture_as_pdf_outlined)),
                ],
                selected: {_format},
                onSelectionChanged: (s) => setState(() => _format = s.first),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _busy ? null : () => _generate(type),
                icon: _busy
                    ? const SizedBox(
                        width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.download),
                label: Text(context.tr('report_generate')),
              ),
              const SizedBox(height: 8),
              Text(context.tr('report_server_note'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall),
            ]),
    );
  }
}
