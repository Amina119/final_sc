import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_scaffold.dart';
import '../../../app/routes.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/providers.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/paged_list_view.dart';
import '../data/academics_models.dart';
import 'academic_forms.dart';
import 'academics_providers.dart';

/// Courses / Lecturers / Groups management (tabs).
class AcademicsScreen extends ConsumerStatefulWidget {
  const AcademicsScreen({super.key});

  @override
  ConsumerState<AcademicsScreen> createState() => _AcademicsScreenState();
}

class _AcademicsScreenState extends ConsumerState<AcademicsScreen>
    with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 3, vsync: this)
    ..addListener(() => setState(() {}));
  final _reload = [0, 0, 0];
  String _courseSearch = '';
  String _lecturerSearch = '';
  Timer? _debounce;

  @override
  void dispose() {
    _tabs.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _search(void Function(String) apply, String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => setState(() => apply(value.trim())));
  }

  void _bump(int tab) => setState(() => _reload[tab]++);

  Future<void> _add() async {
    final tab = _tabs.index;
    final Future<bool> form = switch (tab) {
      0 => showCourseForm(context),
      1 => showLecturerForm(context),
      _ => showGroupForm(context),
    };
    if (await form) {
      _bump(tab);
      ref.invalidate(groupsLookupProvider);
      ref.invalidate(coursesLookupProvider);
      ref.invalidate(lecturersLookupProvider);
    }
  }

  Future<void> _archive(String name, Future<void> Function() action, int tab) async {
    final ok = await showConfirmDialog(
      context,
      title: context.tr('archive'),
      message: context.tr('archive_confirm', {'name': name}),
      confirmLabel: context.tr('archive'),
      destructive: true,
    );
    if (!ok) return;
    try {
      await action();
      if (mounted) showSnack(context, context.tr('archived'));
      _bump(tab);
    } catch (e) {
      if (mounted) showErrorSnack(context, e);
    }
  }

  Widget _searchField(String hint, void Function(String) apply) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        child: TextField(
          decoration: InputDecoration(
              isDense: true, hintText: hint, prefixIcon: const Icon(Icons.search)),
          onChanged: (v) => _search(apply, v),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final canEdit = ref.watch(sessionProvider).can(Permission.editAcademics);
    final repo = ref.watch(academicsRepositoryProvider);
    final scheme = Theme.of(context).colorScheme;
    final fabLabel = [
      context.tr('course_new'),
      context.tr('lecturer_new'),
      context.tr('group_new'),
    ][_tabs.index];
    return AppScaffold(
      title: context.tr('nav_academics'),
      bottom: TabBar(controller: _tabs, tabs: [
        Tab(text: context.tr('courses')),
        Tab(text: context.tr('lecturers')),
        Tab(text: context.tr('groups')),
      ]),
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              onPressed: _add, icon: const Icon(Icons.add), label: Text(fabLabel))
          : null,
      body: TabBarView(controller: _tabs, children: [
        Column(children: [
          _searchField(context.tr('search_course'), (v) => _courseSearch = v),
          Expanded(
            child: PagedListView<Course>(
              key: ValueKey(('courses', _courseSearch, _reload[0])),
              fetch: (page) => repo.courses(search: _courseSearch, page: page),
              emptyMessage: context.tr('no_courses'),
              itemBuilder: (context, c) => ListTile(
                title: Text(c.label),
                subtitle: Text([
                  c.level?.name,
                  c.speciality?.code,
                  if (c.semester != null) '${context.tr('semester')} ${c.semester}',
                ].whereType<String>().where((s) => s.isNotEmpty).join(' · ')),
                trailing: c.isArchived
                    ? StatusChip(label: context.tr('archived'), color: scheme.outline)
                    : canEdit
                        ? _ItemMenu(
                            onEdit: () async {
                              if (await showCourseForm(context, course: c)) _bump(0);
                            },
                            onArchive: () => _archive(c.code, () => repo.archiveCourse(c.id), 0),
                          )
                        : null,
              ),
            ),
          ),
        ]),
        Column(children: [
          _searchField(context.tr('search_lecturer'), (v) => _lecturerSearch = v),
          Expanded(
            child: PagedListView<Lecturer>(
              key: ValueKey(('lecturers', _lecturerSearch, _reload[1])),
              fetch: (page) => repo.lecturers(search: _lecturerSearch, page: page),
              emptyMessage: context.tr('no_lecturers'),
              itemBuilder: (context, l) => ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text(l.fullName),
                subtitle: Text([l.email, l.phone].whereType<String>().join(' · ')),
                trailing: l.isArchived
                    ? StatusChip(label: context.tr('archived'), color: scheme.outline)
                    : canEdit
                        ? _ItemMenu(
                            onEdit: () async {
                              if (await showLecturerForm(context, lecturer: l)) _bump(1);
                            },
                            onArchive: () =>
                                _archive(l.fullName, () => repo.archiveLecturer(l.id), 1),
                          )
                        : null,
              ),
            ),
          ),
        ]),
        PagedListView<GroupSummary>(
          key: ValueKey(('groups', _reload[2])),
          fetch: (page) => repo.groups(page: page),
          emptyMessage: context.tr('no_groups'),
          itemBuilder: (context, g) => ListTile(
            leading: const Icon(Icons.groups_outlined),
            title: Text(g.name),
            subtitle: Text([
              g.academicYear,
              g.level?.name,
              g.speciality?.code,
              if (g.studentsCount != null)
                context.tr('students_count', {'count': g.studentsCount}),
            ].whereType<String>().join(' · ')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              await context.push(Routes.group(g.id));
              _bump(2);
            },
          ),
        ),
      ]),
    );
  }
}

class _ItemMenu extends StatelessWidget {
  const _ItemMenu({required this.onEdit, required this.onArchive});
  final VoidCallback onEdit;
  final VoidCallback onArchive;

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
        onSelected: (v) => v == 'edit' ? onEdit() : onArchive(),
        itemBuilder: (context) => [
          PopupMenuItem(value: 'edit', child: Text(context.tr('edit'))),
          PopupMenuItem(
            value: 'archive',
            child: Text(context.tr('archive'),
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        ],
      );
}
