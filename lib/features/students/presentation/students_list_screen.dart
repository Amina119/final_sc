import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_scaffold.dart';
import '../../../app/routes.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/providers.dart';
import '../../../core/widgets/form_fields.dart';
import '../../../core/widgets/paged_list_view.dart';
import '../../academics/presentation/academics_providers.dart';
import '../../reference/presentation/reference_providers.dart';
import '../data/student_models.dart';
import 'student_widgets.dart';
import 'students_providers.dart';

class StudentsListScreen extends ConsumerStatefulWidget {
  const StudentsListScreen({super.key, this.initialFeeStatus});
  final FeeStatus? initialFeeStatus;

  @override
  ConsumerState<StudentsListScreen> createState() => _StudentsListScreenState();
}

class _StudentsListScreenState extends ConsumerState<StudentsListScreen> {
  late StudentFilters _filters = StudentFilters(feeStatus: widget.initialFeeStatus);
  final _search = TextEditingController();
  Timer? _debounce;
  int _reload = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      setState(() => _filters = _filters.withSearch(value.trim()));
    });
  }

  Future<void> _openFilters() async {
    final result = await showModalBottomSheet<StudentFilters>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _FilterSheet(initial: _filters),
    );
    if (result != null) setState(() => _filters = result);
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = ref.watch(sessionProvider).can(Permission.editStudents);
    final repo = ref.watch(studentsRepositoryProvider);
    return AppScaffold(
      title: context.tr('nav_students'),
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              onPressed: () async {
                await context.push(Routes.newStudent);
                if (mounted) setState(() => _reload++);
              },
              icon: const Icon(Icons.person_add_alt),
              label: Text(context.tr('add_student')),
            )
          : null,
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _search,
                onChanged: _onSearch,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: context.tr('search_name_matricule'),
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _search.clear();
                            _onSearch('');
                          },
                        ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Badge(
              isLabelVisible: _filters.activeCount > 0,
              label: Text('${_filters.activeCount}'),
              child: IconButton.filledTonal(
                tooltip: context.tr('filters'),
                icon: const Icon(Icons.filter_list),
                onPressed: _openFilters,
              ),
            ),
          ]),
        ),
        Expanded(
          child: PagedListView<StudentSummary>(
            key: ValueKey((_filters, _reload)),
            fetch: (page) => repo.list(_filters, page: page),
            emptyMessage: context.tr('no_students'),
            emptyIcon: Icons.school_outlined,
            itemBuilder: (context, s) => StudentTile(
              student: s,
              onTap: () => context.push(Routes.student(s.id)),
            ),
          ),
        ),
      ]),
    );
  }
}

class _FilterSheet extends ConsumerStatefulWidget {
  const _FilterSheet({required this.initial});
  final StudentFilters initial;

  @override
  ConsumerState<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends ConsumerState<_FilterSheet> {
  late int? _level = widget.initial.levelId;
  late int? _speciality = widget.initial.specialityId;
  late int? _group = widget.initial.groupId;
  late FeeStatus? _fee = widget.initial.feeStatus;

  @override
  Widget build(BuildContext context) {
    final levels = ref.watch(levelsProvider).valueOrNull ?? const [];
    final specialities = ref.watch(specialitiesProvider).valueOrNull ?? const [];
    final groups = ref.watch(groupsLookupProvider).valueOrNull ?? const [];
    return Padding(
      padding: EdgeInsets.fromLTRB(
          16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(context.tr('filters'), style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 16),
        SelectField(
          label: context.tr('level'),
          items: levels,
          value: _level,
          itemValue: (l) => l.id,
          itemLabel: (l) => l.name,
          allowAll: true,
          onChanged: (l) => setState(() => _level = l?.id),
        ),
        const SizedBox(height: 12),
        SelectField(
          label: context.tr('speciality'),
          items: specialities,
          value: _speciality,
          itemValue: (s) => s.id,
          itemLabel: (s) => s.label,
          allowAll: true,
          onChanged: (s) => setState(() => _speciality = s?.id),
        ),
        const SizedBox(height: 12),
        SelectField(
          label: context.tr('group'),
          items: groups,
          value: _group,
          itemValue: (g) => g.id,
          itemLabel: (g) => g.name,
          allowAll: true,
          onChanged: (g) => setState(() => _group = g?.id),
        ),
        const SizedBox(height: 12),
        SelectField<FeeStatus>(
          label: context.tr('fee_status'),
          items: const [FeeStatus.ok, FeeStatus.notOk],
          value: _fee,
          itemLabel: (f) =>
              f == FeeStatus.ok ? context.tr('fee_ok') : context.tr('fee_not_ok'),
          allowAll: true,
          onChanged: (f) => setState(() => _fee = f),
        ),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.pop(
                  context, StudentFilters(search: widget.initial.search)),
              child: Text(context.tr('reset')),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton(
              onPressed: () => Navigator.pop(
                context,
                StudentFilters(
                  search: widget.initial.search,
                  levelId: _level,
                  specialityId: _speciality,
                  groupId: _group,
                  feeStatus: _fee,
                ),
              ),
              child: Text(context.tr('apply')),
            ),
          ),
        ]),
      ]),
    );
  }
}
