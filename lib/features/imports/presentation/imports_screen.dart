import 'package:file_picker/file_picker.dart';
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
import '../../../core/widgets/file_actions.dart';
import '../../../core/widgets/paged_list_view.dart';
import '../data/import_models.dart';
import 'imports_providers.dart';

class ImportsScreen extends ConsumerStatefulWidget {
  const ImportsScreen({super.key});

  @override
  ConsumerState<ImportsScreen> createState() => _ImportsScreenState();
}

class _ImportsScreenState extends ConsumerState<ImportsScreen> {
  ImportType? _type;
  ImportType? _historyFilter;
  bool _busy = false;
  int _reload = 0;

  List<ImportType> _allowedTypes() {
    final session = ref.read(sessionProvider);
    return [
      if (session.can(Permission.importStudents)) ImportType.students,
      if (session.can(Permission.importPayments)) ImportType.payments,
    ];
  }

  Future<void> _pickAndUpload(ImportType type) async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['xlsx'],
      dialogTitle: context.tr('import_pick_file'),
    );
    if (file == null || !mounted) return;
    if (!file.name.toLowerCase().endsWith('.xlsx')) {
      showSnack(context, context.tr('import_only_xlsx'));
      return;
    }
    setState(() => _busy = true);
    try {
      final bytes = await file.readAsBytes();
      final preview = await ref
          .read(importsRepositoryProvider)
          .preview(type: type, bytes: bytes, fileName: file.name);
      if (!mounted) return;
      final confirmed = await context.push<bool>(Routes.importPreview, extra: preview);
      if (confirmed == true && mounted) setState(() => _reload++);
    } catch (e) {
      if (mounted) showErrorSnack(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _downloadTemplate(ImportType type) async {
    setState(() => _busy = true);
    try {
      final file = await ref.read(importsRepositoryProvider).template(type);
      if (mounted) await offerFileActions(context, file);
    } catch (e) {
      if (mounted) showErrorSnack(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(sessionProvider);
    final allowed = _allowedTypes();
    final type = _type != null && allowed.contains(_type) ? _type! : allowed.firstOrNull;
    return AppScaffold(
      title: context.tr('nav_imports'),
      body: Column(children: [
        if (type != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (allowed.length > 1)
                    SegmentedButton<ImportType>(
                      segments: [
                        for (final t in allowed)
                          ButtonSegment(value: t, label: Text(context.tr('import_type_${t.name}'))),
                      ],
                      selected: {type},
                      onSelectionChanged: (s) => setState(() => _type = s.first),
                    )
                  else
                    Text(context.tr('import_type_${type.name}'),
                        style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Text(context.tr('import_columns_${type.name}'),
                      style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 12),
                  if (_busy) const LinearProgressIndicator(),
                  const SizedBox(height: 4),
                  Row(children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _busy ? null : () => _pickAndUpload(type),
                        icon: const Icon(Icons.upload_file),
                        label: Text(context.tr('import_upload')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : () => _downloadTemplate(type),
                        icon: const Icon(Icons.download),
                        label: Text(context.tr('import_template')),
                      ),
                    ),
                  ]),
                ]),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Row(children: [
            Expanded(
              child: Text(context.tr('import_history'),
                  style: Theme.of(context).textTheme.titleMedium),
            ),
            DropdownButton<ImportType?>(
              value: _historyFilter,
              underline: const SizedBox.shrink(),
              items: [
                DropdownMenuItem(value: null, child: Text(context.tr('all'))),
                for (final t in ImportType.values)
                  DropdownMenuItem(value: t, child: Text(context.tr('import_type_${t.name}'))),
              ],
              onChanged: (v) => setState(() => _historyFilter = v),
            ),
          ]),
        ),
        Expanded(
          child: PagedListView<ImportRecord>(
            key: ValueKey((_historyFilter, _reload)),
            fetch: (page) => ref
                .read(importsRepositoryProvider)
                .history(type: _historyFilter, page: page),
            emptyMessage: context.tr('no_imports'),
            itemBuilder: (context, r) => _ImportTile(record: r),
          ),
        ),
      ]),
    );
  }
}

class _ImportTile extends StatelessWidget {
  const _ImportTile({required this.record});
  final ImportRecord record;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(record.importType == ImportType.payments
          ? Icons.payments_outlined
          : Icons.people_outline),
      title: Text(record.fileName),
      subtitle: Text(
          '${record.uploadedBy?.fullName ?? '-'} · ${formatDateTime(record.createdAt)}'),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(context.tr('rows_ok_count', {'count': record.rowsOk}),
              style: TextStyle(color: scheme.ok)),
          Text(context.tr('rows_rejected_count', {'count': record.rowsRejected}),
              style: TextStyle(color: record.rowsRejected > 0 ? scheme.error : null)),
        ],
      ),
    );
  }
}
