import '../../../core/network/paginated.dart';
import '../data/student_models.dart';

abstract class StudentsRepository {
  /// Page 1 falls back to the last cached list when offline.
  Future<Paginated<StudentSummary>> list(
    StudentFilters filters, {
    int page = 1,
    int perPage = 20,
  });
  Future<StudentDetail> get(int id);
  Future<StudentDetail> create(StudentInput input);
  Future<StudentDetail> update(int id, StudentInput input);
  Future<Paginated<Payment>> payments(int id, {int page = 1, int perPage = 20});
  Future<List<CourseAttendance>> attendance(int id);
  Future<CampusDays> campusDays(int id, DateTime month);
  Future<List<StudentCard>> cards(int id);
  Future<List<ExamEligibility>> examEligibility(int id);
}
