import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../data/fee_plan_models.dart';
import '../data/fee_plans_repositories.dart';
import '../domain/fee_plans_repository.dart';

final feePlansRepositoryProvider = Provider<FeePlansRepository>((ref) {
  if (ref.watch(appConfigProvider).useMock) {
    return FeePlansMockRepository(ref.watch(mockDbProvider));
  }
  return FeePlansApiRepository(ref.watch(apiClientProvider));
});

/// Plans for one academic year (null = all years).
final feePlansProvider = FutureProvider.autoDispose.family<List<FeePlan>, String?>(
    (ref, year) => ref.watch(feePlansRepositoryProvider).list(academicYear: year));
