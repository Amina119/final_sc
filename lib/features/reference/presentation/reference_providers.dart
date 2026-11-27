import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/refs.dart';
import '../../../core/providers.dart';
import '../data/reference_repositories.dart';
import '../domain/reference_repository.dart';

final referenceRepositoryProvider = Provider<ReferenceRepository>((ref) {
  if (ref.watch(appConfigProvider).useMock) {
    return ReferenceMockRepository(ref.watch(mockDbProvider));
  }
  return ReferenceApiRepository(ref.watch(apiClientProvider));
});

final levelsProvider = FutureProvider<List<LevelRef>>(
    (ref) => ref.watch(referenceRepositoryProvider).levels());

final specialitiesProvider = FutureProvider<List<SpecialityRef>>(
    (ref) => ref.watch(referenceRepositoryProvider).specialities());
