import '../../../core/network/paginated.dart';
import '../data/academics_models.dart';

abstract class AcademicsRepository {
  Future<Paginated<Course>> courses({
    int? levelId,
    int? specialityId,
    int? semester,
    String? search,
    int page = 1,
    int perPage = 20,
  });
  Future<void> createCourse(CourseInput input);
  Future<void> updateCourse(int id, CourseInput input);
  Future<void> archiveCourse(int id);

  Future<Paginated<Lecturer>> lecturers({
    String? search,
    int page = 1,
    int perPage = 20,
  });
  Future<void> createLecturer(LecturerInput input);
  Future<void> updateLecturer(int id, LecturerInput input);
  Future<void> archiveLecturer(int id);

  Future<Paginated<GroupSummary>> groups({
    String? academicYear,
    int? levelId,
    int page = 1,
    int perPage = 20,
  });
  Future<GroupDetail> group(int id);
  Future<void> createGroup(GroupInput input);
  Future<void> updateGroup(int id, GroupInput input);
  Future<void> setDelegates(
    int groupId, {
    required int? delegateStudentId,
    required int? assistantStudentId,
  });
  Future<void> setGroupCourses(int groupId, List<CourseAssignmentInput> courses);
}
