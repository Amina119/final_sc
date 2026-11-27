import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_scaffold.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/models/refs.dart';
import '../../../core/providers.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/form_fields.dart';
import '../../../core/widgets/state_views.dart';
import '../../students/presentation/student_picker.dart';
import '../data/academics_models.dart';
import 'academic_forms.dart';
import 'academics_providers.dart';

class GroupDetailScreen extends ConsumerWidget {
  const GroupDetailScreen({super.key, required this.groupId});
  final int groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(groupDetailProvider(groupId));
    final canEdit = ref.watch(sessionProvider).can(Permission.editAcademics);
    return AppScaffold(
      title: value.valueOrNull?.name ?? context.tr('group'),
      showDrawer: false,
      actions: [
        if (canEdit && value.hasValue)
          IconButton(
            tooltip: context.tr('edit'),
            icon: const Icon(Icons.edit_outlined),
            onPressed: () async {
              if (await showGroupForm(context, group: value.requireValue)) {
                ref.invalidate(groupDetailProvider(groupId));
                ref.invalidate(groupsLookupProvider);
              }
            },
          ),
      ],
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(groupDetailProvider(groupId).future),
        child: AsyncValueView(
          value: value,
          onRetry: () => ref.invalidate(groupDetailProvider(groupId)),
          data: (g) => _GroupBody(group: g, canEdit: canEdit),
        ),
      ),
    );
  }
}

class _GroupBody extends ConsumerWidget {
  const _GroupBody({required this.group, required this.canEdit});
  final GroupDetail group;
  final bool canEdit;

  Future<void> _changeDelegate(BuildContext context, WidgetRef ref, {required bool assistant}) async {
    final student = await showStudentPicker(
      context,
      title: assistant ? context.tr('assistant_delegate') : context.tr('delegate'),
      groupId: group.id,
    );
    if (student == null || !context.mounted) return;
    final ok = await showConfirmDialog(
      context,
      title: assistant ? context.tr('assistant_delegate') : context.tr('delegate'),
      message: context.tr('delegate_confirm', {'name': student.fullName, 'group': group.name}),
    );
    if (!ok) return;
    try {
      await ref.read(academicsRepositoryProvider).setDelegates(
            group.id,
            delegateStudentId: assistant ? group.delegate?.id : student.id,
            assistantStudentId: assistant ? student.id : group.assistant?.id,
          );
      ref.invalidate(groupDetailProvider(group.id));
      if (context.mounted) showSnack(context, context.tr('saved'));
    } catch (e) {
      if (context.mounted) showErrorSnack(context, e);
    }
  }

  Widget _person(BuildContext context, WidgetRef ref, String label, StudentRef? s, bool assistant) =>
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.how_to_reg_outlined),
        title: Text(label),
        subtitle: Text(s == null ? context.tr('none') : '${s.fullName} · ${s.matricule}'),
        trailing: canEdit
            ? TextButton(
                onPressed: () => _changeDelegate(context, ref, assistant: assistant),
                child: Text(context.tr('change')),
              )
            : null,
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          SectionCard(
            title: group.name,
            child: Column(children: [
              InfoRow(context.tr('academic_year'), group.academicYear),
              InfoRow(context.tr('level'), group.level?.name ?? '-'),
              InfoRow(context.tr('speciality'), group.speciality?.label ?? '-'),
              InfoRow(context.tr('students'), '${group.studentsCount}'),
              InfoRow(context.tr('attendance_device'), group.device?.deviceCode ?? '-'),
            ]),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: context.tr('delegates'),
            child: Column(children: [
              _person(context, ref, context.tr('delegate'), group.delegate, false),
              _person(context, ref, context.tr('assistant_delegate'), group.assistant, true),
            ]),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: context.tr('courses_and_lecturers'),
            trailing: canEdit
                ? TextButton.icon(
                    onPressed: () async {
                      final saved = await showDialog<bool>(
                        context: context,
                        builder: (_) => _AssignCoursesDialog(group: group),
                      );
                      if (saved == true) ref.invalidate(groupDetailProvider(group.id));
                    },
                    icon: const Icon(Icons.edit_outlined),
                    label: Text(context.tr('edit')),
                  )
                : null,
            child: group.courses.isEmpty
                ? Text(context.tr('no_courses'))
                : Column(children: [
                    for (final a in group.courses)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        leading: const Icon(Icons.menu_book_outlined),
                        title: Text(a.course.label),
                        subtitle: Text(a.lecturer?.fullName ?? '-'),
                      ),
                  ]),
          ),
        ],
      );
}

class _Row {
  _Row(this.courseId, this.lecturerId);
  int? courseId;
  int? lecturerId;
}

/// Replaces the group's course/lecturer list (`PUT /groups/{id}/courses`).
class _AssignCoursesDialog extends ConsumerStatefulWidget {
  const _AssignCoursesDialog({required this.group});
  final GroupDetail group;

  @override
  ConsumerState<_AssignCoursesDialog> createState() => _AssignCoursesDialogState();
}

class _AssignCoursesDialogState extends ConsumerState<_AssignCoursesDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _rows = [
    for (final a in widget.group.courses) _Row(a.course.id, a.lecturer?.id),
  ];
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(academicsRepositoryProvider).setGroupCourses(widget.group.id, [
        for (final r in _rows) (courseId: r.courseId!, lecturerId: r.lecturerId!),
      ]);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(context, e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final courses = ref.watch(coursesLookupProvider);
    final lecturers = ref.watch(lecturersLookupProvider);
    final levelId = widget.group.level?.id;
    final courseOptions = (courses.valueOrNull ?? const <Course>[])
        .where((c) => levelId == null || c.level == null || c.level!.id == levelId)
        .toList();
    final lecturerOptions = lecturers.valueOrNull ?? const <Lecturer>[];
    final loading = courses.isLoading || lecturers.isLoading;
    return AlertDialog(
      title: Text(context.tr('courses_and_lecturers')),
      content: SizedBox(
        width: double.maxFinite,
        child: loading
            ? const SizedBox(height: 120, child: LoadingView())
            : Form(
                key: _formKey,
                child: ListView(shrinkWrap: true, children: [
                  for (var i = 0; i < _rows.length; i++)
                    Padding(
                      key: ObjectKey(_rows[i]),
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(children: [
                        Expanded(
                          child: Column(children: [
                            SelectField(
                              label: context.tr('course'),
                              items: courseOptions,
                              value: _rows[i].courseId,
                              itemValue: (c) => c.id,
                              itemLabel: (c) => c.label,
                              required: true,
                              onChanged: (c) => setState(() => _rows[i].courseId = c?.id),
                            ),
                            const SizedBox(height: 8),
                            SelectField(
                              label: context.tr('lecturer'),
                              items: lecturerOptions,
                              value: _rows[i].lecturerId,
                              itemValue: (l) => l.id,
                              itemLabel: (l) => l.fullName,
                              required: true,
                              onChanged: (l) => setState(() => _rows[i].lecturerId = l?.id),
                            ),
                          ]),
                        ),
                        IconButton(
                          tooltip: context.tr('remove'),
                          icon: const Icon(Icons.remove_circle_outline),
                          onPressed: () => setState(() => _rows.removeAt(i)),
                        ),
                      ]),
                    ),
                  TextButton.icon(
                    onPressed: () => setState(() => _rows.add(_Row(null, null))),
                    icon: const Icon(Icons.add),
                    label: Text(context.tr('add_course')),
                  ),
                  if (_error != null)
                    Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ]),
              ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('cancel'))),
        FilledButton(
          onPressed: _saving || loading ? null : _save,
          child: Text(context.tr('save')),
        ),
      ],
    );
  }
}
