import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../data/imports_repositories.dart';
import '../domain/imports_repository.dart';

final importsRepositoryProvider = Provider<ImportsRepository>((ref) {
  if (ref.watch(appConfigProvider).useMock) {
    return ImportsMockRepository(ref.watch(mockDbProvider));
  }
  return ImportsApiRepository(ref.watch(apiClientProvider));
});
