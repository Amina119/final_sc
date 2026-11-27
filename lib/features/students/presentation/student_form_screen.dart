import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_scaffold.dart';
import '../../../app/routes.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/form_fields.dart';
import '../../../core/widgets/state_views.dart';
import '../../academics/presentation/academics_providers.dart';
import '../../reference/presentation/reference_providers.dart';
import '../data/student_models.dart';
import 'students_providers.dart';

/// Create (studentId == null) or edit a student. Same fields as the
/// Excel template: matricule, full name, level, speciality, group.
class StudentFormScreen extends ConsumerStatefulWidget {
  const StudentFormScreen({super.key, this.studentId});
  final int? studentId;

  @override
  ConsumerState<StudentFormScreen> createState() => _StudentFormScreenState();
}

class _StudentFormScreenState extends ConsumerState<StudentFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _matricule = TextEditingController();
  final _fullName = TextEditingController();
  int? _levelId;
  int? _specialityId;
  int? _groupId;
  bool _prefilled = false;
  bool _saving = false;
  String? _error;
  Map<String, String> _fieldErrors = const {};

  bool get _isEdit => widget.studentId != null;

  @override
  void dispose() {
    _matricule.dispose();
    _fullName.dispose();
    super.dispose();
  }

  void _prefill(StudentDetail s) {
    if (_prefilled) return;
    _prefilled = true;
    _matricule.text = s.matricule;
    _fullName.text = s.fullName;
    _levelId = s.level?.id;
    _specialityId = s.speciality?.id;
    _groupId = s.group?.id;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
      _fieldErrors = const {};
    });
    final input = StudentInput(
      matricule: _matricule.text.trim(),
      fullName: _fullName.text.trim(),
      levelId: _levelId!,
      specialityId: _specialityId!,
      groupId: _groupId,
    );
    final repo = ref.read(studentsRepositoryProvider);
    try {
      if (_isEdit) {
        await repo.update(widget.studentId!, input);
        ref.invalidate(studentDetailProvider(widget.studentId!));
        if (!mounted) return;
        showSnack(context, context.tr('saved'));
        context.pop(true);
      } else {
        final created = await repo.create(input);
        if (!mounted) return;
        showSnack(context, context.tr('student_created'));
        context.pushReplacement(Routes.student(created.id));
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _fieldErrors = e.fields;
        _error = e.kind == ApiErrorKind.conflict && e.fields.isEmpty
            ? context.tr('matricule_exists')
            : errorMessage(context, e);
        if (e.kind == ApiErrorKind.conflict && e.fields.isEmpty) {
          _fieldErrors = {'matricule': context.tr('matricule_exists')};
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(context, e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = _isEdit ? context.tr('edit_student') : context.tr('add_student');
    if (_isEdit) {
      final detail = ref.watch(studentDetailProvider(widget.studentId!));
      if (!detail.hasValue) {
        return AppScaffold(
          title: title,
          showDrawer: false,
          body: AsyncValueView(
            value: detail,
            onRetry: () => ref.invalidate(studentDetailProvider(widget.studentId!)),
            data: (_) => const SizedBox.shrink(),
          ),
        );
      }
      _prefill(detail.requireValue);
    }
    final levels = ref.watch(levelsProvider);
    final specialities = ref.watch(specialitiesProvider);
    final groups = ref.watch(groupsLookupProvider);
    final groupOptions = (groups.valueOrNull ?? const []).where((g) =>
        (_levelId == null || g.level == null || g.level!.id == _levelId) &&
        (_specialityId == null || g.speciality == null || g.speciality!.id == _specialityId)).toList();
    final lookupError = levels.error ?? specialities.error ?? groups.error;

    return AppScaffold(
      title: title,
      showDrawer: false,
      body: Form(
        key: _formKey,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (lookupError != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(errorMessage(context, lookupError),
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          TextFormField(
            controller: _matricule,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: context.tr('matricule'),
              errorText: _fieldErrors['matricule'],
            ),
            validator: (v) =>
                v == null || v.trim().isEmpty ? context.tr('field_required') : null,
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _fullName,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: context.tr('full_name'),
              errorText: _fieldErrors['full_name'],
            ),
            validator: (v) =>
                v == null || v.trim().isEmpty ? context.tr('field_required') : null,
          ),
          const SizedBox(height: 16),
          SelectField(
            label: context.tr('level'),
            items: levels.valueOrNull ?? const [],
            value: _levelId,
            itemValue: (l) => l.id,
            itemLabel: (l) => l.name,
            required: true,
            onChanged: (l) => setState(() => _levelId = l?.id),
          ),
          const SizedBox(height: 16),
          SelectField(
            label: context.tr('speciality'),
            items: specialities.valueOrNull ?? const [],
            value: _specialityId,
            itemValue: (s) => s.id,
            itemLabel: (s) => s.label,
            required: true,
            onChanged: (s) => setState(() => _specialityId = s?.id),
          ),
          const SizedBox(height: 16),
          SelectField(
            label: context.tr('group'),
            items: groupOptions,
            value: _groupId,
            itemValue: (g) => g.id,
            itemLabel: (g) => g.name,
            allowAll: true,
            nullLabel: context.tr('none'),
            onChanged: (g) => setState(() => _groupId = g?.id),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(_error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.save_outlined),
            label: Text(context.tr('save')),
          ),
        ]),
      ),
    );
  }
}
