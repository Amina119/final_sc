import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_scaffold.dart';
import '../../../app/routes.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/models/refs.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/form_fields.dart';
import '../../../core/widgets/state_views.dart';
import '../../devices/data/device_models.dart';
import '../../devices/presentation/devices_providers.dart';
import '../../students/presentation/student_picker.dart';
import '../../students/presentation/students_providers.dart';
import '../data/card_models.dart';
import 'cards_providers.dart';

class CardsScreen extends ConsumerStatefulWidget {
  const CardsScreen({super.key});

  @override
  ConsumerState<CardsScreen> createState() => _CardsScreenState();
}

class _CardsScreenState extends ConsumerState<CardsScreen> {
  bool _busy = false;

  Future<void> _disableLostCard() async {
    final student = await showStudentPicker(context, title: context.tr('card_disable_pick'));
    if (student == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final detail = await ref.read(studentsRepositoryProvider).get(student.id);
      if (!mounted) return;
      setState(() => _busy = false);
      final card = detail.activeCard;
      if (card == null) {
        showSnack(context, context.tr('no_active_card_for', {'name': detail.fullName}));
        return;
      }
      await confirmAndDisableCard(context, ref, card: card, studentName: detail.fullName);
    } catch (e) {
      if (mounted) showErrorSnack(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppScaffold(
        title: context.tr('nav_cards'),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          if (_busy) const LinearProgressIndicator(),
          SectionCard(
            title: context.tr('card_register_title'),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(context.tr('card_register_help')),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => context.push(Routes.cardRegistration),
                icon: const Icon(Icons.contactless_outlined),
                label: Text(context.tr('card_register_start')),
              ),
            ]),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: context.tr('card_disable_title'),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(context.tr('card_disable_help')),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error),
                onPressed: _busy ? null : _disableLostCard,
                icon: const Icon(Icons.block),
                label: Text(context.tr('card_disable_pick')),
              ),
            ]),
          ),
        ]),
      );
}

class CardRegistrationScreen extends ConsumerStatefulWidget {
  const CardRegistrationScreen({super.key, this.studentId});
  final int? studentId;

  @override
  ConsumerState<CardRegistrationScreen> createState() => _CardRegistrationScreenState();
}

class _CardRegistrationScreenState extends ConsumerState<CardRegistrationScreen> {
  static const _pollEvery = Duration(seconds: 2);
  static const _timeout = Duration(minutes: 2);

  StudentRef? _student;
  int? _deviceId;
  CardRegistration? _registration;
  DateTime? _startedAt;
  Timer? _timer;
  bool _starting = false;
  bool _polling = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    if (widget.studentId != null) _loadStudent(widget.studentId!);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _loadStudent(int id) async {
    try {
      final s = await ref.read(studentsRepositoryProvider).get(id);
      if (mounted) {
        setState(() => _student =
            StudentRef(id: s.id, matricule: s.matricule, fullName: s.fullName));
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _pickStudent() async {
    final s = await showStudentPicker(context);
    if (s != null) {
      setState(() =>
          _student = StudentRef(id: s.id, matricule: s.matricule, fullName: s.fullName));
    }
  }

  Future<void> _start() async {
    setState(() {
      _starting = true;
      _error = null;
      _registration = null;
    });
    try {
      final r = await ref
          .read(cardsRepositoryProvider)
          .startRegistration(studentId: _student!.id, deviceId: _deviceId!);
      if (!mounted) return;
      setState(() {
        _registration = r;
        _startedAt = DateTime.now();
      });
      _timer?.cancel();
      _timer = Timer.periodic(_pollEvery, (_) => _poll());
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _poll() async {
    final current = _registration;
    if (_polling || current == null) return;
    if (DateTime.now().difference(_startedAt!) > _timeout + const Duration(seconds: 10)) {
      _timer?.cancel();
      setState(() => _registration = CardRegistration(
          id: current.id, status: RegistrationStatus.expired));
      return;
    }
    _polling = true;
    try {
      final r = await ref.read(cardsRepositoryProvider).registration(current.id);
      if (!mounted) return;
      setState(() => _registration = r);
      if (r.isFinished) _timer?.cancel();
    } catch (e) {
      // Keep polling through short network glitches; show the last error.
      if (mounted) setState(() => _error = e);
    } finally {
      _polling = false;
    }
  }

  void _stop() {
    _timer?.cancel();
    setState(() => _registration = null);
  }

  @override
  Widget build(BuildContext context) {
    final devices = ref.watch(devicesProvider);
    final adminDevices = (devices.valueOrNull ?? const [])
        .where((d) => d.deviceType == 'admin' && d.isActive)
        .toList();
    if (_deviceId == null && adminDevices.length == 1) _deviceId = adminDevices.first.id;
    final pending = _registration?.status == RegistrationStatus.pending;
    final scheme = Theme.of(context).colorScheme;

    return AppScaffold(
      title: context.tr('card_register_title'),
      showDrawer: false,
      body: ListView(padding: const EdgeInsets.all(16), children: [
        SectionCard(
          title: '1. ${context.tr('choose_student')}',
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.person_outline),
            title: Text(_student?.fullName ?? context.tr('none')),
            subtitle: _student == null ? null : Text(_student!.matricule),
            trailing: TextButton(
              onPressed: pending ? null : _pickStudent,
              child: Text(context.tr('choose')),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: '2. ${context.tr('choose_admin_device')}',
          child: devices.when(
            loading: () => const LinearProgressIndicator(),
            error: (e, _) => Text(errorMessage(context, e)),
            data: (_) => adminDevices.isEmpty
                ? Text(context.tr('no_admin_device'))
                : SelectField<Device>(
                    label: context.tr('admin_device'),
                    items: adminDevices,
                    value: _deviceId,
                    itemValue: (d) => d.id,
                    itemLabel: (d) => '${d.deviceCode} · ${context.tr('mode_${d.mode}')}',
                    onChanged: pending ? (_) {} : (d) => setState(() => _deviceId = d?.id),
                  ),
          ),
        ),
        const SizedBox(height: 16),
        if (_registration == null)
          FilledButton.icon(
            onPressed: _student == null || _deviceId == null || _starting ? null : _start,
            icon: _starting
                ? const SizedBox(
                    width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.play_arrow),
            label: Text(context.tr('card_register_start')),
          )
        else
          _StatusPanel(
            registration: _registration!,
            startedAt: _startedAt,
            timeout: _timeout,
            onCancel: _stop,
            onRetry: _start,
            onDone: () => context.pop(),
          ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(errorMessage(context, _error!), style: TextStyle(color: scheme.error)),
        ],
      ]),
    );
  }
}

class _StatusPanel extends StatelessWidget {
  const _StatusPanel({
    required this.registration,
    required this.startedAt,
    required this.timeout,
    required this.onCancel,
    required this.onRetry,
    required this.onDone,
  });

  final CardRegistration registration;
  final DateTime? startedAt;
  final Duration timeout;
  final VoidCallback onCancel;
  final VoidCallback onRetry;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    switch (registration.status) {
      case RegistrationStatus.pending:
        final elapsed = startedAt == null ? Duration.zero : DateTime.now().difference(startedAt!);
        final left = timeout - elapsed;
        final seconds = left.isNegative ? 0 : left.inSeconds;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text(context.tr('card_waiting'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(context.tr('card_time_left', {
                'time': '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}',
              })),
              const SizedBox(height: 16),
              OutlinedButton(onPressed: onCancel, child: Text(context.tr('cancel'))),
            ]),
          ),
        );
      case RegistrationStatus.completed:
        return _result(context, Icons.check_circle, scheme.ok,
            context.tr('card_registered', {'uid': registration.cardUid ?? '-'}),
            FilledButton(onPressed: onDone, child: Text(context.tr('done'))));
      case RegistrationStatus.rejected:
        return _result(
            context,
            Icons.error,
            scheme.error,
            registration.message?.toLowerCase().contains('already in use') ?? false
                ? context.tr('card_in_use', {'uid': registration.cardUid ?? '-'})
                : (registration.message ?? context.tr('card_rejected')),
            FilledButton(onPressed: onRetry, child: Text(context.tr('retry'))));
      case RegistrationStatus.expired:
        return _result(context, Icons.timer_off, scheme.warning, context.tr('card_expired'),
            FilledButton(onPressed: onRetry, child: Text(context.tr('retry'))));
    }
  }

  Widget _result(BuildContext context, IconData icon, Color color, String text, Widget action) =>
      Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(children: [
            Icon(icon, size: 56, color: color),
            const SizedBox(height: 12),
            Text(text,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 16),
            action,
          ]),
        ),
      );
}
