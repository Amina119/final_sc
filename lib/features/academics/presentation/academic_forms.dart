import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_localizations.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/form_fields.dart';
import '../../../core/widgets/state_views.dart';
import '../../reference/presentation/reference_providers.dart';
import '../data/academics_models.dart';
import 'academics_providers.dart';

/// Shared shell for the small create/edit dialogs. [onSave] performs the
/// API call; the dialog pops `true` on success and shows server errors.
class _FormDialog extends StatefulWidget {
  const _FormDialog({required this.title, required this.fields, required this.onSave});
  final String title;
  final List<Widget> fields;
  final Future<void> Function() onSave;

  @override
  State<_FormDialog> createState() => _FormDialogState();
}

class _FormDialogState extends State<_FormDialog> {
  final _formKey = GlobalKey<FormState>();
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave();
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _error = [
              errorMessage(context, e),
              ...e.fields.entries.map((f) => '${f.key}: ${f.value}'),
            ].join('\n'));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final f in widget.fields) ...[f, const SizedBox(height: 12)],
              if (_error != null)
                Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ]),
          ),
        ),
        actions: [
          TextButton(
              onPressed: _saving ? null : () => Navigator.pop(context),
              child: Text(context.tr('cancel'))),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(context.tr('save')),
          ),
        ],
      );
}

String? _required(BuildContext context, String? v) =>
    v == null || v.trim().isEmpty ? context.tr('field_required') : null;

Future<bool> showCourseForm(BuildContext context, {Course? course}) async =>
    await showDialog<bool>(context: context, builder: (_) => _CourseForm(course: course)) ??
    false;

class _CourseForm extends ConsumerStatefulWidget {
  const _CourseForm({this.course});
  final Course? course;

  @override
  ConsumerState<_CourseForm> createState() => _CourseFormState();
}

class _CourseFormState extends ConsumerState<_CourseForm> {
  late final _code = TextEditingController(text: widget.course?.code);
  late final _title = TextEditingController(text: widget.course?.title);
  late int? _levelId = widget.course?.level?.id;
  late int? _specialityId = widget.course?.speciality?.id;
  late int _semester = widget.course?.semester ?? 1;

  @override
  void dispose() {
    _code.dispose();
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final levels = ref.watch(levelsProvider).valueOrNull ?? const [];
    final specialities = ref.watch(specialitiesProvider).valueOrNull ?? const [];
    return _FormDialog(
      title: widget.course == null ? context.tr('course_new') : context.tr('course_edit'),
      onSave: () {
        final input = CourseInput(
          code: _code.text.trim(),
          title: _title.text.trim(),
          levelId: _levelId!,
          specialityId: _specialityId!,
          semester: _semester,
        );
        final repo = ref.read(academicsRepositoryProvider);
        return widget.course == null
            ? repo.createCourse(input)
            : repo.updateCourse(widget.course!.id, input);
      },
      fields: [
        TextFormField(
          controller: _code,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(labelText: context.tr('course_code')),
          validator: (v) => _required(context, v),
        ),
        TextFormField(
          controller: _title,
          decoration: InputDecoration(labelText: context.tr('course_title')),
          validator: (v) => _required(context, v),
        ),
        SelectField(
          label: context.tr('level'),
          items: levels,
          value: _levelId,
          itemValue: (l) => l.id,
          itemLabel: (l) => l.name,
          required: true,
          onChanged: (l) => setState(() => _levelId = l?.id),
        ),
        SelectField(
          label: context.tr('speciality'),
          items: specialities,
          value: _specialityId,
          itemValue: (s) => s.id,
          itemLabel: (s) => s.label,
          required: true,
          onChanged: (s) => setState(() => _specialityId = s?.id),
        ),
        SelectField<int>(
          label: context.tr('semester'),
          items: const [1, 2],
          value: _semester,
          itemLabel: (s) => '$s',
          required: true,
          onChanged: (s) => setState(() => _semester = s ?? 1),
        ),
      ],
    );
  }
}

Future<bool> showLecturerForm(BuildContext context, {Lecturer? lecturer}) async =>
    await showDialog<bool>(
        context: context, builder: (_) => _LecturerForm(lecturer: lecturer)) ??
    false;

class _LecturerForm extends ConsumerStatefulWidget {
  const _LecturerForm({this.lecturer});
  final Lecturer? lecturer;

  @override
  ConsumerState<_LecturerForm> createState() => _LecturerFormState();
}

class _LecturerFormState extends ConsumerState<_LecturerForm> {
  late final _name = TextEditingController(text: widget.lecturer?.fullName);
  late final _email = TextEditingController(text: widget.lecturer?.email);
  late final _phone = TextEditingController(text: widget.lecturer?.phone);
  late final _card = TextEditingController(text: widget.lecturer?.cardUid);

  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _card]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _orNull(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  @override
  Widget build(BuildContext context) => _FormDialog(
        title: widget.lecturer == null
            ? context.tr('lecturer_new')
            : context.tr('lecturer_edit'),
        onSave: () {
          final input = LecturerInput(
            fullName: _name.text.trim(),
            email: _orNull(_email),
            phone: _orNull(_phone),
            cardUid: _orNull(_card)?.toUpperCase(),
          );
          final repo = ref.read(academicsRepositoryProvider);
          return widget.lecturer == null
              ? repo.createLecturer(input)
              : repo.updateLecturer(widget.lecturer!.id, input);
        },
        fields: [
          TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: context.tr('full_name')),
            validator: (v) => _required(context, v),
          ),
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(labelText: context.tr('email')),
          ),
          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(labelText: context.tr('phone')),
          ),
          TextFormField(
            controller: _card,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(labelText: context.tr('card_uid')),
          ),
        ],
      );
}

Future<bool> showGroupForm(BuildContext context, {GroupDetail? group}) async =>
    await showDialog<bool>(context: context, builder: (_) => _GroupForm(group: group)) ??
    false;

class _GroupForm extends ConsumerStatefulWidget {
  const _GroupForm({this.group});
  final GroupDetail? group;

  @override
  ConsumerState<_GroupForm> createState() => _GroupFormState();
}

class _GroupFormState extends ConsumerState<_GroupForm> {
  late final _name = TextEditingController(text: widget.group?.name);
  late String _year = widget.group?.academicYear ?? currentAcademicYear();
  late int? _levelId = widget.group?.level?.id;
  late int? _specialityId = widget.group?.speciality?.id;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final levels = ref.watch(levelsProvider).valueOrNull ?? const [];
    final specialities = ref.watch(specialitiesProvider).valueOrNull ?? const [];
    return _FormDialog(
      title: widget.group == null ? context.tr('group_new') : context.tr('group_edit'),
      onSave: () {
        final input = GroupInput(
          name: _name.text.trim(),
          academicYear: _year,
          levelId: _levelId!,
          specialityId: _specialityId!,
        );
        final repo = ref.read(academicsRepositoryProvider);
        return widget.group == null
            ? repo.createGroup(input)
            : repo.updateGroup(widget.group!.id, input);
      },
      fields: [
        TextFormField(
          controller: _name,
          decoration: InputDecoration(labelText: context.tr('group_name')),
          validator: (v) => _required(context, v),
        ),
        SelectField<String>(
          label: context.tr('academic_year'),
          items: {...academicYearOptions(), _year}.toList(),
          value: _year,
          itemLabel: (y) => y,
          required: true,
          onChanged: (y) => setState(() => _year = y ?? _year),
        ),
        SelectField(
          label: context.tr('level'),
          items: levels,
          value: _levelId,
          itemValue: (l) => l.id,
          itemLabel: (l) => l.name,
          required: true,
          onChanged: (l) => setState(() => _levelId = l?.id),
        ),
        SelectField(
          label: context.tr('speciality'),
          items: specialities,
          value: _specialityId,
          itemValue: (s) => s.id,
          itemLabel: (s) => s.label,
          required: true,
          onChanged: (s) => setState(() => _specialityId = s?.id),
        ),
      ],
    );
  }
}
