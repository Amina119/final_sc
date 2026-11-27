import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_scaffold.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/form_fields.dart';
import '../../../core/widgets/state_views.dart';
import '../../academics/presentation/academics_providers.dart';
import '../data/device_models.dart';
import 'devices_providers.dart';

class DevicesScreen extends ConsumerWidget {
  const DevicesScreen({super.key});

  Future<void> _syncAll(BuildContext context, WidgetRef ref) async {
    try {
      final result = await ref.read(devicesRepositoryProvider).syncNow();
      if (context.mounted) {
        showSnack(context, context.tr('sync_requested', {'count': result.requested}));
      }
      ref.invalidate(devicesProvider);
    } catch (e) {
      if (context.mounted) showErrorSnack(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final value = ref.watch(devicesProvider);
    return AppScaffold(
      title: context.tr('nav_devices'),
      actions: [
        if (session.can(Permission.syncDevices))
          TextButton.icon(
            onPressed: () => _syncAll(context, ref),
            icon: const Icon(Icons.sync),
            label: Text(context.tr('sync_all')),
          ),
      ],
      floatingActionButton: session.can(Permission.manageDevices)
          ? FloatingActionButton.extended(
              onPressed: () => _register(context, ref),
              icon: const Icon(Icons.add),
              label: Text(context.tr('device_register')),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(devicesProvider.future),
        child: AsyncValueView(
          value: value,
          onRetry: () => ref.invalidate(devicesProvider),
          data: (devices) => devices.isEmpty
              ? EmptyView(message: context.tr('no_devices'), icon: Icons.router_outlined)
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
                  itemCount: devices.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, i) => _DeviceCard(device: devices[i]),
                ),
        ),
      ),
    );
  }

  Future<void> _register(BuildContext context, WidgetRef ref) async {
    final created = await showDialog<DeviceCreated>(
      context: context,
      builder: (_) => const _RegisterDeviceDialog(),
    );
    if (created == null || !context.mounted) return;
    ref.invalidate(devicesProvider);
    await showSecretDialog(context,
        title: context.tr('device_api_key_for', {'code': created.deviceCode}),
        secret: created.apiKey);
  }
}

class _DeviceCard extends ConsumerWidget {
  const _DeviceCard({required this.device});
  final Device device;

  Future<void> _run(BuildContext context, WidgetRef ref, Future<void> Function() action,
      String doneKey) async {
    try {
      await action();
      if (context.mounted) showSnack(context, context.tr(doneKey));
      ref.invalidate(devicesProvider);
    } catch (e) {
      if (context.mounted) showErrorSnack(context, e);
    }
  }

  Future<void> _switchMode(BuildContext context, WidgetRef ref) async {
    final mode = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(context.tr('device_switch_mode')),
        children: [
          for (final m in device.availableModes)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, m),
              child: Row(children: [
                Icon(m == device.mode ? Icons.radio_button_checked : Icons.radio_button_off),
                const SizedBox(width: 12),
                Text(context.tr('mode_$m')),
              ]),
            ),
        ],
      ),
    );
    if (mode == null || mode == device.mode || !context.mounted) return;
    final ok = await showConfirmDialog(
      context,
      title: context.tr('device_switch_mode'),
      message: context.tr('device_switch_mode_confirm', {
        'code': device.deviceCode,
        'mode': context.tr('mode_$mode'),
      }),
    );
    if (!ok || !context.mounted) return;
    await _run(context, ref,
        () => ref.read(devicesRepositoryProvider).setMode(device.id, mode), 'device_mode_changed');
  }

  Future<void> _assignGroup(BuildContext context, WidgetRef ref) async {
    final groupId = await showDialog<int?>(
      context: context,
      builder: (_) => _AssignGroupDialog(current: device.group?.id),
    );
    if (groupId == null || !context.mounted) return;
    await _run(
        context,
        ref,
        () => ref.read(devicesRepositoryProvider)
            .update(device.id, groupId: groupId == 0 ? null : groupId, isActive: device.isActive),
        'saved');
  }

  Future<void> _regenerate(BuildContext context, WidgetRef ref) async {
    final ok = await showConfirmDialog(
      context,
      title: context.tr('device_regenerate_key'),
      message: context.tr('device_regenerate_confirm', {'code': device.deviceCode}),
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    try {
      final key = await ref.read(devicesRepositoryProvider).regenerateKey(device.id);
      if (context.mounted) {
        await showSecretDialog(context,
            title: context.tr('device_api_key_for', {'code': device.deviceCode}), secret: key);
      }
    } catch (e) {
      if (context.mounted) showErrorSnack(context, e);
    }
  }

  Future<void> _revoke(BuildContext context, WidgetRef ref) async {
    final ok = await showConfirmDialog(
      context,
      title: context.tr('device_revoke'),
      message: context.tr('device_revoke_confirm', {'code': device.deviceCode}),
      confirmLabel: context.tr('device_revoke'),
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    await _run(context, ref, () => ref.read(devicesRepositoryProvider).revoke(device.id),
        'device_revoked');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final scheme = Theme.of(context).colorScheme;
    final canManage = session.can(Permission.manageDevices);
    final canMode = session.can(Permission.switchDeviceMode) && device.availableModes.length > 1;
    final canSync = session.can(Permission.syncDevices);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 4, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            OnlineDot(online: device.isOnline),
            const SizedBox(width: 8),
            Expanded(
              child: Text(device.deviceCode, style: Theme.of(context).textTheme.titleMedium),
            ),
            if (canManage || canMode || canSync)
              PopupMenuButton<String>(
                onSelected: (action) => switch (action) {
                  'sync' => _run(context, ref,
                      () => ref.read(devicesRepositoryProvider).syncNow(deviceIds: [device.id]),
                      'sync_requested_one'),
                  'mode' => _switchMode(context, ref),
                  'group' => _assignGroup(context, ref),
                  'key' => _regenerate(context, ref),
                  'revoke' => _revoke(context, ref),
                  _ => Future<void>.value(),
                },
                itemBuilder: (context) => [
                  if (canSync && device.isActive)
                    PopupMenuItem(value: 'sync', child: Text(context.tr('sync_now'))),
                  if (canMode && device.isActive)
                    PopupMenuItem(value: 'mode', child: Text(context.tr('device_switch_mode'))),
                  if (canManage) ...[
                    PopupMenuItem(value: 'group', child: Text(context.tr('device_assign_group'))),
                    PopupMenuItem(value: 'key', child: Text(context.tr('device_regenerate_key'))),
                    if (device.isActive)
                      PopupMenuItem(
                        value: 'revoke',
                        child: Text(context.tr('device_revoke'),
                            style: TextStyle(color: scheme.error)),
                      ),
                  ],
                ],
              ),
          ]),
          Wrap(spacing: 6, runSpacing: 4, children: [
            StatusChip(label: context.tr('device_type_${device.deviceType}'), color: scheme.primary),
            StatusChip(label: context.tr('mode_${device.mode}'), color: scheme.tertiary),
            if (!device.isActive)
              StatusChip(label: context.tr('device_revoked_label'), color: scheme.error),
          ]),
          const SizedBox(height: 8),
          Text('${context.tr('group')}: ${device.group?.name ?? '-'}'),
          Text(
            '${context.tr('last_sync')}: ${formatDateTime(device.lastSyncAt)} · '
            '${device.isOnline ? context.tr('online') : context.tr('offline')}',
            style: TextStyle(color: device.isOnline ? scheme.ok : scheme.outline),
          ),
          if (canSync && device.isActive)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _run(context, ref,
                    () => ref.read(devicesRepositoryProvider).syncNow(deviceIds: [device.id]),
                    'sync_requested_one'),
                icon: const Icon(Icons.sync),
                label: Text(context.tr('sync_now')),
              ),
            ),
        ]),
      ),
    );
  }
}

class _AssignGroupDialog extends ConsumerStatefulWidget {
  const _AssignGroupDialog({this.current});
  final int? current;

  @override
  ConsumerState<_AssignGroupDialog> createState() => _AssignGroupDialogState();
}

class _AssignGroupDialogState extends ConsumerState<_AssignGroupDialog> {
  late int? _groupId = widget.current;

  @override
  Widget build(BuildContext context) {
    final groups = ref.watch(groupsLookupProvider);
    return AlertDialog(
      title: Text(context.tr('device_assign_group')),
      content: groups.when(
        loading: () => const SizedBox(height: 80, child: LoadingView()),
        error: (e, _) => Text(errorMessage(context, e)),
        data: (list) => SelectField(
          label: context.tr('group'),
          items: list,
          value: _groupId,
          itemValue: (g) => g.id,
          itemLabel: (g) => g.name,
          allowAll: true,
          nullLabel: context.tr('none'),
          onChanged: (g) => setState(() => _groupId = g?.id),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('cancel'))),
        FilledButton(
          // 0 = no group (null would mean "cancelled").
          onPressed: () => Navigator.pop(context, _groupId ?? 0),
          child: Text(context.tr('save')),
        ),
      ],
    );
  }
}

class _RegisterDeviceDialog extends ConsumerStatefulWidget {
  const _RegisterDeviceDialog();

  @override
  ConsumerState<_RegisterDeviceDialog> createState() => _RegisterDeviceDialogState();
}

class _RegisterDeviceDialogState extends ConsumerState<_RegisterDeviceDialog> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  String _type = 'attendance';
  int? _groupId;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final created = await ref.read(devicesRepositoryProvider).register(
            deviceCode: _code.text.trim().toUpperCase(),
            deviceType: _type,
            groupId: _type == 'attendance' ? _groupId : null,
          );
      if (mounted) Navigator.pop(context, created);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = errorMessage(context, e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final groups = ref.watch(groupsLookupProvider).valueOrNull ?? const [];
    return AlertDialog(
      title: Text(context.tr('device_register')),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: _code,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                  labelText: context.tr('device_code'), hintText: 'ATT-L1NET-B'),
              validator: (v) =>
                  v == null || v.trim().isEmpty ? context.tr('field_required') : null,
            ),
            const SizedBox(height: 12),
            SelectField<String>(
              label: context.tr('device_type'),
              items: Device.types,
              value: _type,
              itemLabel: (t) => context.tr('device_type_$t'),
              required: true,
              onChanged: (t) => setState(() => _type = t ?? _type),
            ),
            if (_type == 'attendance') ...[
              const SizedBox(height: 12),
              SelectField(
                label: context.tr('group'),
                items: groups,
                value: _groupId,
                itemValue: (g) => g.id,
                itemLabel: (g) => g.name,
                allowAll: true,
                nullLabel: context.tr('none'),
                onChanged: (g) => setState(() => _groupId = g?.id),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('cancel'))),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(context.tr('device_register')),
        ),
      ],
    );
  }
}
