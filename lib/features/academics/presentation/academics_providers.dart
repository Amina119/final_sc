import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../data/academics_api_repository.dart';
import '../data/academics_mock_repository.dart';
import '../data/academics_models.dart';
import '../domain/academics_repository.dart';

final academicsRepositoryProvider = Provider<AcademicsRepository>((ref) {
  if (ref.watch(appConfigProvider).useMock) {
    return AcademicsMockRepository(ref.watch(mockDbProvider));
  }
  return AcademicsApiRepository(ref.watch(apiClientProvider));
});

/// Lookup lists for dropdowns (first 100 entries).
final groupsLookupProvider = FutureProvider.autoDispose<List<GroupSummary>>(
    (ref) async => (await ref
            .watch(academicsRepositoryProvider)
            .groups(perPage: 100))
        .items);

final coursesLookupProvider = FutureProvider.autoDispose<List<Course>>(
    (ref) async => (await ref
            .watch(academicsRepositoryProvider)
            .courses(perPage: 100))
        .items
        .where((c) => !c.isArchived)
        .toList());

final lecturersLookupProvider = FutureProvider.autoDispose<List<Lecturer>>(
    (ref) async => (await ref
            .watch(academicsRepositoryProvider)
            .lecturers(perPage: 100))
        .items
        .where((l) => !l.isArchived)
        .toList());

final groupDetailProvider = FutureProvider.autoDispose.family<GroupDetail, int>(
    (ref, id) => ref.watch(academicsRepositoryProvider).group(id));
