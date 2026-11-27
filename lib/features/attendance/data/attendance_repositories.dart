import '../../../core/mock/mock_db.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/paginated.dart';
import '../../../core/utils/json.dart';
import '../domain/attendance_repository.dart';
import 'attendance_models.dart';

class AttendanceApiRepository implements AttendanceRepository {
  AttendanceApiRepository(this._api);
  final ApiClient _api;

  @override
  Future<Paginated<AttendanceSession>> sessions(SessionFilters filters,
          {int page = 1, int perPage = 20}) async =>
      Paginated.fromJson(
          await _api.get('/attendance/sessions',
              query: {...filters.toQuery(), 'page': page, 'per_page': perPage}),
          AttendanceSession.fromJson);

  @override
  Future<AttendanceSessionDetail> session(int id) async =>
      AttendanceSessionDetail.fromJson(asJson(await _api.get('/attendance/sessions/$id')));

  @override
  Future<Paginated<AttendanceSession>> lecturerAbsences({
    int? lecturerId,
    DateTime? from,
    DateTime? to,
    int page = 1,
    int perPage = 20,
  }) async =>
      Paginated.fromJson(
          await _api.get('/attendance/lecturer-absences', query: {
            'lecturer_id': lecturerId,
            'from': from == null ? null : toApiDate(from),
            'to': to == null ? null : toApiDate(to),
            'page': page,
            'per_page': perPage,
          }),
          AttendanceSession.fromJson);
}

class AttendanceMockRepository implements AttendanceRepository {
  AttendanceMockRepository(this._db);
  final MockDb _db;

  bool _inRange(Json s, DateTime? from, DateTime? to) {
    final date = DateTime.parse(s['session_date'] as String);
    return (from == null || !date.isBefore(DateTime(from.year, from.month, from.day))) &&
        (to == null || !date.isAfter(DateTime(to.year, to.month, to.day)));
  }

  List<Json> _sorted(Iterable<Json> rows) => rows.toList()
    ..sort((a, b) => (b['session_date'] as String).compareTo(a['session_date'] as String));

  @override
  Future<Paginated<AttendanceSession>> sessions(SessionFilters f,
      {int page = 1, int perPage = 20}) async {
    await _db.delay();
    final rows = _sorted(_db.sessions.where((s) =>
        (f.groupId == null || s['group']['id'] == f.groupId) &&
        (f.courseId == null || s['course']['id'] == f.courseId) &&
        (f.lecturerId == null || s['lecturer']['id'] == f.lecturerId) &&
        (f.lecturerAbsent == null || s['lecturer_absent'] == f.lecturerAbsent) &&
        _inRange(s, f.from, f.to)));
    return Paginated.fromJson(_db.pageOf(rows, page, perPage), AttendanceSession.fromJson);
  }

  @override
  Future<AttendanceSessionDetail> session(int id) async {
    await _db.delay();
    return AttendanceSessionDetail.fromJson(_db.byId(_db.sessions, id, 'Session'));
  }

  @override
  Future<Paginated<AttendanceSession>> lecturerAbsences({
    int? lecturerId,
    DateTime? from,
    DateTime? to,
    int page = 1,
    int perPage = 20,
  }) =>
      sessions(
        SessionFilters(lecturerId: lecturerId, from: from, to: to, lecturerAbsent: true),
        page: page,
        perPage: perPage,
      );
}
