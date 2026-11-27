import '../../../core/mock/mock_db.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/paginated.dart';
import '../../../core/utils/json.dart';
import '../domain/students_repository.dart';
import 'student_models.dart';

class StudentsMockRepository implements StudentsRepository {
  StudentsMockRepository(this._db);
  final MockDb _db;

  Json _student(int id) => _db.byId(_db.students, id, 'Student');

  @override
  Future<Paginated<StudentSummary>> list(
    StudentFilters filters, {
    int page = 1,
    int perPage = 20,
  }) async {
    await _db.delay();
    final q = filters.search.trim().toLowerCase();
    final rows = _db.students.where((s) {
      if (q.isNotEmpty &&
          !(s['full_name'] as String).toLowerCase().contains(q) &&
          !(s['matricule'] as String).toLowerCase().contains(q)) {
        return false;
      }
      if (filters.levelId != null && s['level_id'] != filters.levelId) return false;
      if (filters.specialityId != null && s['speciality_id'] != filters.specialityId) {
        return false;
      }
      if (filters.groupId != null && s['group_id'] != filters.groupId) return false;
      if (filters.feeStatus != null &&
          _db.feeStatusOf(s) != filters.feeStatus!.apiValue) {
        return false;
      }
      return true;
    }).map(_db.studentSummaryJson).toList()
      ..sort((a, b) => (a['full_name'] as String).compareTo(b['full_name'] as String));
    return Paginated.fromJson(_db.pageOf(rows, page, perPage), StudentSummary.fromJson);
  }

  @override
  Future<StudentDetail> get(int id) async {
    await _db.delay();
    return StudentDetail.fromJson(_db.studentDetailJson(_student(id)));
  }

  void _validate(StudentInput input, {int? exceptId}) {
    final exists = _db.students.any((s) =>
        s['id'] != exceptId &&
        (s['matricule'] as String).toLowerCase() == input.matricule.toLowerCase());
    if (exists) {
      _db.conflict('Matricule already exists', {'matricule': 'already exists'});
    }
    if (input.matricule.trim().isEmpty || input.fullName.trim().isEmpty) {
      throw const ApiException(
        kind: ApiErrorKind.validation,
        statusCode: 400,
        code: 'VALIDATION_ERROR',
        message: 'Missing fields',
      );
    }
  }

  @override
  Future<StudentDetail> create(StudentInput input) async {
    await _db.delay();
    _validate(input);
    final student = {
      'id': _db.nextId(),
      'matricule': input.matricule.trim(),
      'full_name': input.fullName.trim(),
      'level_id': input.levelId,
      'speciality_id': input.specialityId,
      'group_id': input.groupId,
      'is_active': true,
      'amount_paid': 0,
    };
    _db.students.add(student);
    return StudentDetail.fromJson(_db.studentDetailJson(student));
  }

  @override
  Future<StudentDetail> update(int id, StudentInput input) async {
    await _db.delay();
    final student = _student(id);
    _validate(input, exceptId: id);
    student
      ..['matricule'] = input.matricule.trim()
      ..['full_name'] = input.fullName.trim()
      ..['level_id'] = input.levelId
      ..['speciality_id'] = input.specialityId
      ..['group_id'] = input.groupId;
    return StudentDetail.fromJson(_db.studentDetailJson(student));
  }

  @override
  Future<Paginated<Payment>> payments(int id, {int page = 1, int perPage = 20}) async {
    await _db.delay();
    _student(id);
    final rows = _db.payments.where((p) => p['student_id'] == id).toList()
      ..sort((a, b) => (b['payment_date'] as String).compareTo(a['payment_date'] as String));
    return Paginated.fromJson(_db.pageOf(rows, page, perPage), Payment.fromJson);
  }

  @override
  Future<List<CourseAttendance>> attendance(int id) async {
    await _db.delay();
    return asList(_db.courseAttendance(id), CourseAttendance.fromJson);
  }

  @override
  Future<CampusDays> campusDays(int id, DateTime month) async {
    await _db.delay();
    _student(id);
    return CampusDays.fromJson(_db.campusDays(id, toApiMonth(month)));
  }

  @override
  Future<List<StudentCard>> cards(int id) async {
    await _db.delay();
    _student(id);
    final rows = _db.cards.where((c) => c['student_id'] == id).map(_db.cardJson).toList()
      ..sort((a, b) => (b['registered_at'] as String).compareTo(a['registered_at'] as String));
    return asList(rows, StudentCard.fromJson);
  }

  @override
  Future<List<ExamEligibility>> examEligibility(int id) async {
    await _db.delay();
    final student = _student(id);
    final group = _db.groups.where((g) => g['id'] == student['group_id']).firstOrNull;
    final courseIds = group == null
        ? <int>{}
        : {for (final c in group['courses'] as List) c['course']['id'] as int};
    return [
      for (final exam in _db.exams.where((e) => courseIds.contains(e['course_id'])))
        ExamEligibility.fromJson(_db.eligibilityFor(student, exam)),
    ];
  }
}
