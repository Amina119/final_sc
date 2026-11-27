import '../../../core/mock/mock_db.dart';
import '../../../core/network/paginated.dart';
import '../../../core/utils/json.dart';
import '../domain/academics_repository.dart';
import 'academics_models.dart';

class AcademicsMockRepository implements AcademicsRepository {
  AcademicsMockRepository(this._db);
  final MockDb _db;

  bool _matches(String? search, List<Object?> fields) {
    final q = search?.trim().toLowerCase() ?? '';
    return q.isEmpty || fields.any((f) => '${f ?? ''}'.toLowerCase().contains(q));
  }

  void _checkUnique(List<Json> table, String field, String value, int? exceptId) {
    if (table.any((e) => e['id'] != exceptId && '${e[field]}'.toLowerCase() == value.toLowerCase())) {
      _db.conflict('$field already exists', {field: 'already exists'});
    }
  }

  @override
  Future<Paginated<Course>> courses({
    int? levelId,
    int? specialityId,
    int? semester,
    String? search,
    int page = 1,
    int perPage = 20,
  }) async {
    await _db.delay();
    final rows = _db.courses.where((c) =>
        (levelId == null || c['level']['id'] == levelId) &&
        (specialityId == null || c['speciality']['id'] == specialityId) &&
        (semester == null || c['semester'] == semester) &&
        _matches(search, [c['code'], c['title']])).toList();
    return Paginated.fromJson(_db.pageOf(rows, page, perPage), Course.fromJson);
  }

  Json _courseJson(CourseInput input, int id) => {
        'id': id,
        'code': input.code,
        'title': input.title,
        'level': _db.levelRef(input.levelId),
        'speciality': _db.specialityRef(input.specialityId),
        'semester': input.semester,
        'is_archived': false,
      };

  @override
  Future<void> createCourse(CourseInput input) async {
    await _db.delay();
    _checkUnique(_db.courses, 'code', input.code, null);
    _db.courses.add(_courseJson(input, _db.nextId()));
  }

  @override
  Future<void> updateCourse(int id, CourseInput input) async {
    await _db.delay();
    _checkUnique(_db.courses, 'code', input.code, id);
    final course = _db.byId(_db.courses, id, 'Course');
    course.addAll(_courseJson(input, id)..remove('is_archived'));
  }

  @override
  Future<void> archiveCourse(int id) async {
    await _db.delay();
    _db.byId(_db.courses, id, 'Course')['is_archived'] = true;
  }

  @override
  Future<Paginated<Lecturer>> lecturers({String? search, int page = 1, int perPage = 20}) async {
    await _db.delay();
    final rows = _db.lecturers
        .where((l) => _matches(search, [l['full_name'], l['email'], l['phone']]))
        .toList();
    return Paginated.fromJson(_db.pageOf(rows, page, perPage), Lecturer.fromJson);
  }

  @override
  Future<void> createLecturer(LecturerInput input) async {
    await _db.delay();
    _db.lecturers.add({'id': _db.nextId(), ...input.toJson(), 'is_archived': false});
  }

  @override
  Future<void> updateLecturer(int id, LecturerInput input) async {
    await _db.delay();
    _db.byId(_db.lecturers, id, 'Lecturer').addAll(input.toJson());
  }

  @override
  Future<void> archiveLecturer(int id) async {
    await _db.delay();
    _db.byId(_db.lecturers, id, 'Lecturer')['is_archived'] = true;
  }

  @override
  Future<Paginated<GroupSummary>> groups({
    String? academicYear,
    int? levelId,
    int page = 1,
    int perPage = 20,
  }) async {
    await _db.delay();
    final rows = _db.groups.where((g) =>
        (academicYear == null || g['academic_year'] == academicYear) &&
        (levelId == null || g['level']['id'] == levelId)).toList();
    return Paginated.fromJson(_db.pageOf(rows, page, perPage), GroupSummary.fromJson);
  }

  @override
  Future<GroupDetail> group(int id) async {
    await _db.delay();
    return GroupDetail.fromJson(_db.byId(_db.groups, id, 'Group'));
  }

  @override
  Future<void> createGroup(GroupInput input) async {
    await _db.delay();
    _db.groups.add({
      'id': _db.nextId(),
      'name': input.name,
      'academic_year': input.academicYear,
      'level': _db.levelRef(input.levelId),
      'speciality': _db.specialityRef(input.specialityId),
      'delegate': null,
      'assistant': null,
      'courses': <Json>[],
      'students_count': 0,
      'device': null,
    });
  }

  @override
  Future<void> updateGroup(int id, GroupInput input) async {
    await _db.delay();
    _db.byId(_db.groups, id, 'Group').addAll({
      'name': input.name,
      'academic_year': input.academicYear,
      'level': _db.levelRef(input.levelId),
      'speciality': _db.specialityRef(input.specialityId),
    });
  }

  @override
  Future<void> setDelegates(int groupId,
      {required int? delegateStudentId, required int? assistantStudentId}) async {
    await _db.delay();
    if (delegateStudentId != null && delegateStudentId == assistantStudentId) {
      _db.businessRule('Delegate and assistant must be different students');
    }
    _db.byId(_db.groups, groupId, 'Group').addAll({
      'delegate': delegateStudentId == null ? null : _db.studentRef(delegateStudentId),
      'assistant': assistantStudentId == null ? null : _db.studentRef(assistantStudentId),
    });
  }

  @override
  Future<void> setGroupCourses(int groupId, List<CourseAssignmentInput> courses) async {
    await _db.delay();
    _db.byId(_db.groups, groupId, 'Group')['courses'] = [
      for (final c in courses)
        {'course': _db.courseRef(c.courseId), 'lecturer': _db.lecturerRef(c.lecturerId)},
    ];
  }
}
