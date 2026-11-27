import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../data/student_models.dart';
import '../data/students_api_repository.dart';
import '../data/students_mock_repository.dart';
import '../domain/students_repository.dart';

final studentsRepositoryProvider = Provider<StudentsRepository>((ref) {
  if (ref.watch(appConfigProvider).useMock) {
    return StudentsMockRepository(ref.watch(mockDbProvider));
  }
  return StudentsApiRepository(
      ref.watch(apiClientProvider), ref.watch(cacheStoreProvider));
});

final studentDetailProvider = FutureProvider.autoDispose
    .family<StudentDetail, int>(
        (ref, id) => ref.watch(studentsRepositoryProvider).get(id));

final studentAttendanceProvider = FutureProvider.autoDispose
    .family<List<CourseAttendance>, int>(
        (ref, id) => ref.watch(studentsRepositoryProvider).attendance(id));

final studentCardsProvider = FutureProvider.autoDispose
    .family<List<StudentCard>, int>(
        (ref, id) => ref.watch(studentsRepositoryProvider).cards(id));

final studentExamEligibilityProvider = FutureProvider.autoDispose
    .family<List<ExamEligibility>, int>(
        (ref, id) => ref.watch(studentsRepositoryProvider).examEligibility(id));

final campusDaysProvider = FutureProvider.autoDispose
    .family<CampusDays, ({int studentId, DateTime month})>((ref, key) =>
        ref.watch(studentsRepositoryProvider).campusDays(key.studentId, key.month));
