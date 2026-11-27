import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/paginated.dart';
import '../../../core/storage/cache_store.dart';
import '../../../core/utils/json.dart';
import '../domain/students_repository.dart';
import 'student_models.dart';

class StudentsApiRepository implements StudentsRepository {
  StudentsApiRepository(this._api, this._cache);
  final ApiClient _api;
  final CacheStore _cache;
  static const cacheKey = 'students_list';

  @override
  Future<Paginated<StudentSummary>> list(
    StudentFilters filters, {
    int page = 1,
    int perPage = 20,
  }) async {
    try {
      final json = await _api.get('/students', query: {
        ...filters.toQuery(),
        'page': page,
        'per_page': perPage,
      });
      if (page == 1) await _cache.write(cacheKey, json);
      return Paginated.fromJson(json, StudentSummary.fromJson);
    } on ApiException catch (e) {
      final cached = e.isNetwork && page == 1 ? _cache.read(cacheKey) : null;
      if (cached == null) rethrow;
      final data = asJson(cached.data);
      // The cached snapshot is a single page; do not try to load more.
      return Paginated.fromJson({...data, 'page': 1, 'pages': 1},
          StudentSummary.fromJson,
          cachedAt: cached.savedAt);
    }
  }

  @override
  Future<StudentDetail> get(int id) async =>
      StudentDetail.fromJson(asJson(await _api.get('/students/$id')));

  @override
  Future<StudentDetail> create(StudentInput input) async =>
      StudentDetail.fromJson(
          asJson(await _api.post('/students', body: input.toJson())));

  @override
  Future<StudentDetail> update(int id, StudentInput input) async =>
      StudentDetail.fromJson(
          asJson(await _api.put('/students/$id', body: input.toJson())));

  @override
  Future<Paginated<Payment>> payments(int id,
          {int page = 1, int perPage = 20}) async =>
      Paginated.fromJson(
          await _api.get('/students/$id/payments',
              query: {'page': page, 'per_page': perPage}),
          Payment.fromJson);

  @override
  Future<List<CourseAttendance>> attendance(int id) async =>
      asList(await _api.get('/students/$id/attendance'),
          CourseAttendance.fromJson);

  @override
  Future<CampusDays> campusDays(int id, DateTime month) async =>
      CampusDays.fromJson(asJson(await _api.get('/students/$id/campus-days',
          query: {'month': toApiMonth(month)})));

  @override
  Future<List<StudentCard>> cards(int id) async =>
      asList(await _api.get('/students/$id/cards'), StudentCard.fromJson);

  @override
  Future<List<ExamEligibility>> examEligibility(int id) async =>
      asList(await _api.get('/students/$id/exam-eligibility'),
          ExamEligibility.fromJson);
}
