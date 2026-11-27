import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_localizations.dart';
import '../../../core/widgets/paged_list_view.dart';
import '../data/student_models.dart';
import 'student_widgets.dart';
import 'students_providers.dart';

/// Full-screen search dialog returning the chosen student.
Future<StudentSummary?> showStudentPicker(
  BuildContext context, {
  String? title,
  int? groupId,
}) =>
    showDialog<StudentSummary>(
      context: context,
      builder: (_) => Dialog.fullscreen(
        child: _StudentPicker(title: title, groupId: groupId),
      ),
    );

class _StudentPicker extends ConsumerStatefulWidget {
  const _StudentPicker({this.title, this.groupId});
  final String? title;
  final int? groupId;

  @override
  ConsumerState<_StudentPicker> createState() => _StudentPickerState();
}

class _StudentPickerState extends ConsumerState<_StudentPicker> {
  String _query = '';
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filters = StudentFilters(search: _query, groupId: widget.groupId);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title ?? context.tr('choose_student')),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(64),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: TextField(
              autofocus: true,
              decoration: InputDecoration(
                hintText: context.tr('search_name_matricule'),
                prefixIcon: const Icon(Icons.search),
                isDense: true,
              ),
              onChanged: (v) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 400),
                    () => setState(() => _query = v.trim()));
              },
            ),
          ),
        ),
      ),
      body: PagedListView<StudentSummary>(
        key: ValueKey(filters),
        fetch: (page) =>
            ref.read(studentsRepositoryProvider).list(filters, page: page),
        emptyMessage: context.tr('no_students'),
        itemBuilder: (context, s) => StudentTile(
          student: s,
          onTap: () => Navigator.pop(context, s),
        ),
      ),
    );
  }
}
