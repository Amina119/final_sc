import '../../../core/mock/mock_db.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/paginated.dart';
import '../../../core/utils/json.dart';
import '../domain/exams_repository.dart';
import 'exam_models.dart';

class ExamsApiRepository implements ExamsRepository {
  ExamsApiRepository(this._api);
  final ApiClient _api;

  @override
  Future<Paginated<Exam>> list({
    int? courseId,
    DateTime? from,
    DateTime? to,
    int page = 1,
    int perPage = 20,
  }) async =>
      Paginated.fromJson(
          await _api.get('/exams', query: {
            'course_id': courseId,
            'from': from == null ? null : toApiDate(from),
            'to': to == null ? null : toApiDate(to),
            'page': page,
            'per_page': perPage,
          }),
          Exam.fromJson);

  @override
  Future<void> create(ExamInput input) => _api.post('/exams', body: input.toJson());

  @override
  Future<Paginated<ExamScan>> scans(int examId, {int page = 1, int perPage = 50}) async =>
      Paginated.fromJson(
          await _api.get('/exams/$examId/scans', query: {'page': page, 'per_page': perPage}),
          ExamScan.fromJson);

  @override
  Future<ExamOverride> overrideResult(int examId,
          {required int studentId, required String reason}) async =>
      ExamOverride.fromJson(asJson(await _api.post('/exams/$examId/overrides',
          body: {'student_id': studentId, 'reason': reason})));

  @override
  Future<void> sync(int examId) => _api.post('/exams/$examId/sync');
}

class ExamsMockRepository implements ExamsRepository {
  ExamsMockRepository(this._db);
  final MockDb _db;

  @override
  Future<Paginated<Exam>> list({
    int? courseId,
    DateTime? from,
    DateTime? to,
    int page = 1,
    int perPage = 20,
  }) async {
    await _db.delay();
    final rows = _db.exams.where((e) {
      final date = DateTime.parse(e['exam_date'] as String);
      return (courseId == null || e['course_id'] == courseId) &&
          (from == null || !date.isBefore(DateTime(from.year, from.month, from.day))) &&
          (to == null || !date.isAfter(DateTime(to.year, to.month, to.day)));
    }).map(_db.examJson).toList()
      ..sort((a, b) => (b['exam_date'] as String).compareTo(a['exam_date'] as String));
    return Paginated.fromJson(_db.pageOf(rows, page, perPage), Exam.fromJson);
  }

  @override
  Future<void> create(ExamInput input) async {
    await _db.delay();
    _db.byId(_db.courses, input.courseId, 'Course');
    _db.exams.add({
      'id': _db.nextId(),
      'course_id': input.courseId,
      'exam_date': toApiDate(input.examDate),
      'hall': input.hall,
      'device_id': input.deviceId,
    });
  }

  @override
  Future<Paginated<ExamScan>> scans(int examId, {int page = 1, int perPage = 50}) async {
    await _db.delay();
    final exam = _db.byId(_db.exams, examId, 'Exam');
    final rows = [
      for (final s in _db.examScans.where((s) => s['exam_id'] == examId))
        () {
          final student = _db.byId(_db.students, s['student_id'] as int, 'Student');
          final e = _db.eligibilityFor(student, exam);
          return {
            'student': _db.studentRef(student['id'] as int),
            'scanned_at': s['scanned_at'],
            'is_eligible': e['is_eligible'],
            'reason': e['reason'],
            'override_applied': e['override'] != null,
          };
        }(),
    ];
    return Paginated.fromJson(_db.pageOf(rows, page, perPage), ExamScan.fromJson);
  }

  @override
  Future<ExamOverride> overrideResult(int examId,
      {required int studentId, required String reason}) async {
    await _db.delay();
    _db.byId(_db.exams, examId, 'Exam');
    _db.byId(_db.students, studentId, 'Student');
    final override = {
      'id': _db.nextId(),
      'exam_id': examId,
      'student_id': studentId,
      'reason': reason,
      'approved_by': _db.currentUserRef,
      'created_at': toApiDateTime(DateTime.now()),
    };
    _db.overrides.add(override);
    return ExamOverride.fromJson(override);
  }

  @override
  Future<void> sync(int examId) async {
    await _db.delay();
    _db.byId(_db.exams, examId, 'Exam');
  }
}
