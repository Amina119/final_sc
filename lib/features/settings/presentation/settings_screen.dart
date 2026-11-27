import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_scaffold.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/providers.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/state_views.dart';
import '../../auth/presentation/auth_controller.dart';
import 'settings_controller.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).user;
    final settings = ref.watch(settingsControllerProvider);
    final controller = ref.read(settingsControllerProvider.notifier);
    final config = ref.watch(appConfigProvider);
    return AppScaffold(
      title: context.tr('nav_settings'),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (user != null)
          SectionCard(
            title: context.tr('profile'),
            child: Column(children: [
              InfoRow(context.tr('full_name'), user.fullName),
              InfoRow(context.tr('email'), user.email),
              InfoRow(context.tr('role'), roleLabel(context, user.role)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                OutlinedButton.icon(
                  onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => _EditNameDialog(initial: user.fullName)),
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(context.tr('edit_name')),
                ),
                OutlinedButton.icon(
                  onPressed: () => showDialog<void>(
                      context: context, builder: (_) => const _ChangePasswordDialog()),
                  icon: const Icon(Icons.password),
                  label: Text(context.tr('change_password')),
                ),
              ]),
            ]),
          ),
        const SizedBox(height: 12),
        SectionCard(
          title: context.tr('language'),
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'en', label: Text('English')),
              ButtonSegment(value: 'fr', label: Text('Français')),
            ],
            selected: {settings.locale.languageCode},
            onSelectionChanged: (s) => controller.setLocale(s.first),
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: context.tr('theme'),
          child: SegmentedButton<ThemeMode>(
            segments: [
              ButtonSegment(value: ThemeMode.light, label: Text(context.tr('theme_light')),
                  icon: const Icon(Icons.light_mode_outlined)),
              ButtonSegment(value: ThemeMode.dark, label: Text(context.tr('theme_dark')),
                  icon: const Icon(Icons.dark_mode_outlined)),
              ButtonSegment(value: ThemeMode.system, label: Text(context.tr('theme_system')),
                  icon: const Icon(Icons.settings_suggest_outlined)),
            ],
            selected: {settings.themeMode},
            onSelectionChanged: (s) => controller.setThemeMode(s.first),
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: context.tr('about'),
          child: Column(children: [
            InfoRow(context.tr('environment'), config.environment),
            InfoRow(context.tr('server'),
                config.useMock ? context.tr('mock_data') : config.apiBaseUrl),
          ]),
        ),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
          onPressed: () async {
            final ok = await showConfirmDialog(context,
                title: context.tr('logout'), message: context.tr('logout_confirm'));
            if (ok) await ref.read(authControllerProvider).logout();
          },
          icon: const Icon(Icons.logout),
          label: Text(context.tr('logout')),
        ),
      ]),
    );
  }
}

class _EditNameDialog extends ConsumerStatefulWidget {
  const _EditNameDialog({required this.initial});
  final String initial;

  @override
  ConsumerState<_EditNameDialog> createState() => _EditNameDialogState();
}

class _EditNameDialogState extends ConsumerState<_EditNameDialog> {
  late final _name = TextEditingController(text: widget.initial);
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = context.tr('field_required'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider).updateProfile(_name.text.trim());
      if (!mounted) return;
      showSnack(context, context.tr('saved'));
      Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(context, e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(context.tr('edit_name')),
        content: TextField(
          controller: _name,
          autofocus: true,
          decoration: InputDecoration(labelText: context.tr('full_name'), errorText: _error),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('cancel'))),
          FilledButton(onPressed: _saving ? null : _save, child: Text(context.tr('save'))),
        ],
      );
}

class _ChangePasswordDialog extends ConsumerStatefulWidget {
  const _ChangePasswordDialog();

  @override
  ConsumerState<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends ConsumerState<_ChangePasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;
  String? _error;
  Map<String, String> _fieldErrors = const {};

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
      _fieldErrors = const {};
    });
    try {
      await ref.read(authControllerProvider).changePassword(_current.text, _next.text);
      if (!mounted) return;
      showSnack(context, context.tr('password_changed'));
      Navigator.pop(context);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _fieldErrors = e.fields;
          _error = errorMessage(context, e);
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _requiredValidator(String? v) =>
      v == null || v.isEmpty ? context.tr('field_required') : null;

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(context.tr('change_password')),
        content: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(
                controller: _current,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: context.tr('current_password'),
                  errorText: _fieldErrors['current_password'],
                ),
                validator: _requiredValidator,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _next,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: context.tr('new_password'),
                  errorText: _fieldErrors['new_password'],
                ),
                validator: _requiredValidator,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _confirm,
                obscureText: true,
                decoration: InputDecoration(labelText: context.tr('confirm_password')),
                validator: (v) =>
                    v != _next.text ? context.tr('passwords_dont_match') : null,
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
