import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_scaffold.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/state_views.dart';
import '../data/import_models.dart';
import '../domain/imports_repository.dart';
import 'imports_providers.dart';

/// Shows the server's preview; rejected rows are highlighted.
/// Pops `true` when the import was confirmed.
class ImportPreviewScreen extends ConsumerStatefulWidget {
  const ImportPreviewScreen({super.key, required this.preview});
  final ImportPreview? preview;

  @override
  ConsumerState<ImportPreviewScreen> createState() => _ImportPreviewScreenState();
}

class _ImportPreviewScreenState extends ConsumerState<ImportPreviewScreen> {
  late final ImportsRepository _repository;
  bool _errorsOnly = false;
  bool _busy = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _repository = ref.read(importsRepositoryProvider);
  }

  @override
  void dispose() {
    // Leaving without confirming discards the server-side preview.
    final preview = widget.preview;
    if (!_finished && preview != null) {
      _repository.cancel(preview.previewId).ignore();
    }
    super.dispose();
  }

  Future<void> _cancel() async {
    final preview = widget.preview!;
    setState(() => _busy = true);
    try {
      await _repository.cancel(preview.previewId);
    } catch (_) {
      // The preview expires on the server anyway.
    }
    _finished = true;
    if (mounted) Navigator.pop(context, false);
  }

  Future<void> _confirm() async {
    final preview = widget.preview!;
    final ok = await showConfirmDialog(
      context,
      title: context.tr('import_confirm_title'),
      message: context.tr('import_confirm_message', {
        'ok': preview.rowsOk,
        'rejected': preview.rowsRejected,
      }),
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      final result = await _repository.confirm(preview.previewId);
      _finished = true;
      if (!mounted) return;
      showSnack(context, context.tr('import_done', {
        'saved': result.rowsSaved,
        'rejected': result.rowsRejected,
      }));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showErrorSnack(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = widget.preview;
    if (preview == null) {
      return AppScaffold(
        title: context.tr('import_preview'),
        showDrawer: false,
        body: EmptyView(message: context.tr('import_preview_missing')),
      );
    }
    final rows = _errorsOnly ? preview.rows.where((r) => r.isError).toList() : preview.rows;
    final scheme = Theme.of(context).colorScheme;
    return AppScaffold(
      title: context.tr('import_preview'),
      showDrawer: false,
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Expanded(
              child: OutlinedButton(
                key: const Key('import_cancel'),
                onPressed: _busy ? null : _cancel,
                child: Text(context.tr('cancel')),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                key: const Key('import_confirm'),
                onPressed: _busy || preview.rowsOk == 0 ? null : _confirm,
                child: Text(context.tr('import_confirm_button', {'count': preview.rowsOk})),
              ),
            ),
          ]),
        ),
      ),
      body: Column(children: [
        if (_busy) const LinearProgressIndicator(),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(preview.fileName, style: Theme.of(context).textTheme.titleMedium),
                Text(context.tr('import_type_${preview.type.name}')),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 4, children: [
                  StatusChip(
                      label: context.tr('rows_total_count', {'count': preview.rowsTotal}),
                      color: scheme.primary),
                  StatusChip(
                      label: context.tr('rows_ok_count', {'count': preview.rowsOk}),
                      color: scheme.ok),
                  StatusChip(
                      key: const Key('import_rejected_chip'),
                      label: context.tr('rows_rejected_count', {'count': preview.rowsRejected}),
                      color: scheme.error),
                ]),
                if (preview.expiresAt != null) ...[
                  const SizedBox(height: 8),
                  Text(context.tr('import_expires', {'date': formatDateTime(preview.expiresAt)}),
                      style: Theme.of(context).textTheme.bodySmall),
                ],
              ]),
            ),
          ),
        ),
        SwitchListTile(
          title: Text(context.tr('import_errors_only')),
          value: _errorsOnly,
          onChanged: (v) => setState(() => _errorsOnly = v),
        ),
        Expanded(
          child: rows.isEmpty
              ? EmptyView(message: context.tr('import_no_rows'))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  itemCount: rows.length,
                  itemBuilder: (context, i) => _RowCard(row: rows[i]),
                ),
        ),
      ]),
    );
  }
}

class _RowCard extends StatelessWidget {
  const _RowCard({required this.row});
  final ImportPreviewRow row;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      key: Key('import_row_${row.row}'),
      color: row.isError ? scheme.errorContainer : null,
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(context.tr('row_number', {'row': row.row}),
                style: const TextStyle(fontWeight: FontWeight.bold)),
            const Spacer(),
            row.isError
                ? StatusChip(label: context.tr('row_error'), color: scheme.error, icon: Icons.error_outline)
                : StatusChip(label: context.tr('status_ok'), color: scheme.ok, icon: Icons.check),
          ]),
          const SizedBox(height: 6),
          for (final e in row.data.entries)
            Text('${e.key}: ${_format(e.key, e.value)}',
                style: TextStyle(color: row.isError ? scheme.onErrorContainer : null)),
          for (final error in row.errors)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(children: [
                Icon(Icons.warning_amber, size: 16, color: scheme.error),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(error,
                      style: TextStyle(color: scheme.error, fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
        ]),
      ),
    );
  }

  static String _format(String key, Object? value) {
    if (key == 'amount' && value is num) return formatMoney(value.toInt());
    if (key.endsWith('date') && value is String) {
      final date = DateTime.tryParse(value);
      if (date != null) return formatDate(date);
    }
    return '${value ?? '-'}';
  }
}
