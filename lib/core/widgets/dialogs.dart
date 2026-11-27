import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import 'state_views.dart';

void showSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

void showErrorSnack(BuildContext context, Object error) =>
    showSnack(context, errorMessage(context, error));

/// Confirmation for destructive or sensitive actions.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String? confirmLabel,
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) {
      final scheme = Theme.of(context).colorScheme;
      return AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('cancel')),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: scheme.error,
                    foregroundColor: scheme.onError)
                : null,
            onPressed: () => Navigator.pop(context, true),
            child: Text(confirmLabel ?? context.tr('confirm')),
          ),
        ],
      );
    },
  );
  return result ?? false;
}

/// Asks for a mandatory reason; returns null if cancelled.
Future<String?> showReasonDialog(
  BuildContext context, {
  required String title,
  String? message,
  String? label,
  String? confirmLabel,
}) =>
    showDialog<String>(
      context: context,
      builder: (context) => _ReasonDialog(
        title: title,
        message: message,
        label: label ?? context.tr('reason'),
        confirmLabel: confirmLabel ?? context.tr('confirm'),
      ),
    );

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({
    required this.title,
    required this.message,
    required this.label,
    required this.confirmLabel,
  });
  final String title;
  final String? message;
  final String label;
  final String confirmLabel;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _controller = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: Form(
          key: _formKey,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (widget.message != null) ...[
              Text(widget.message!),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: _controller,
              autofocus: true,
              maxLines: 3,
              decoration: InputDecoration(labelText: widget.label),
              validator: (v) => v == null || v.trim().isEmpty
                  ? context.tr('field_required')
                  : null,
            ),
          ]),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('cancel')),
          ),
          FilledButton(
            onPressed: () {
              if (_formKey.currentState!.validate()) {
                Navigator.pop(context, _controller.text.trim());
              }
            },
            child: Text(widget.confirmLabel),
          ),
        ],
      );
}

/// Shows a secret exactly once (device API key) with a copy button.
Future<void> showSecretDialog(
  BuildContext context, {
  required String title,
  required String secret,
}) =>
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(context.tr('secret_shown_once')),
          const SizedBox(height: 12),
          SelectableText(secret,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 16)),
        ]),
        actions: [
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: secret));
              if (context.mounted) showSnack(context, context.tr('copied'));
            },
            icon: const Icon(Icons.copy),
            label: Text(context.tr('copy')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('done')),
          ),
        ],
      ),
    );
