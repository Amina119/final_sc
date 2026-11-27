import '../../../core/network/api_client.dart';
import '../../../core/network/paginated.dart';
import '../../../core/utils/json.dart';
import '../domain/academics_repository.dart';
import 'academics_models.dart';

class AcademicsApiRepository implements AcademicsRepository {
  AcademicsApiRepository(this._api);
  final ApiClient _api;

  @override
  Future<Paginated<Course>> courses({
    int? levelId,
    int? specialityId,
    int? semester,
    String? search,
    int page = 1,
    int perPage = 20,
  }) async =>
      Paginated.fromJson(
          await _api.get('/courses', query: {
            'level_id': levelId,
            'speciality_id': specialityId,
            'semester': semester,
            'search': search,
            'page': page,
            'per_page': perPage,
          }),
          Course.fromJson);

  @override
  Future<void> createCourse(CourseInput input) =>
      _api.post('/courses', body: input.toJson());

  @override
  Future<void> updateCourse(int id, CourseInput input) =>
      _api.put('/courses/$id', body: input.toJson());

  @override
  Future<void> archiveCourse(int id) => _api.post('/courses/$id/archive');

  @override
  Future<Paginated<Lecturer>> lecturers({
    String? search,
    int page = 1,
    int perPage = 20,
  }) async =>
      Paginated.fromJson(
          await _api.get('/lecturers',
              query: {'search': search, 'page': page, 'per_page': perPage}),
          Lecturer.fromJson);

  @override
  Future<void> createLecturer(LecturerInput input) =>
      _api.post('/lecturers', body: input.toJson());

  @override
  Future<void> updateLecturer(int id, LecturerInput input) =>
      _api.put('/lecturers/$id', body: input.toJson());

  @override
  Future<void> archiveLecturer(int id) => _api.post('/lecturers/$id/archive');

  @override
  Future<Paginated<GroupSummary>> groups({
    String? academicYear,
    int? levelId,
    int page = 1,
    int perPage = 20,
  }) async =>
      Paginated.fromJson(
          await _api.get('/groups', query: {
            'academic_year': academicYear,
            'level_id': levelId,
            'page': page,
            'per_page': perPage,
          }),
          GroupSummary.fromJson);

  @override
  Future<GroupDetail> group(int id) async =>
      GroupDetail.fromJson(asJson(await _api.get('/groups/$id')));

  @override
  Future<void> createGroup(GroupInput input) =>
      _api.post('/groups', body: input.toJson());

  @override
  Future<void> updateGroup(int id, GroupInput input) =>
      _api.put('/groups/$id', body: input.toJson());

  @override
  Future<void> setDelegates(
    int groupId, {
    required int? delegateStudentId,
    required int? assistantStudentId,
  }) =>
      _api.put('/groups/$groupId/delegates', body: {
        'delegate_student_id': delegateStudentId,
        'assistant_student_id': assistantStudentId,
      });

  @override
  Future<void> setGroupCourses(
          int groupId, List<CourseAssignmentInput> courses) =>
      _api.put('/groups/$groupId/courses', body: {
        'courses': [
          for (final c in courses)
            {'course_id': c.courseId, 'lecturer_id': c.lecturerId},
        ],
      });
}
