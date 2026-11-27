import '../../../core/mock/mock_db.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/paginated.dart';
import '../../../core/utils/json.dart';
import '../domain/alerts_repository.dart';
import 'alert_models.dart';

class AlertsApiRepository implements AlertsRepository {
  AlertsApiRepository(this._api);
  final ApiClient _api;

  @override
  Future<Paginated<AdminAlert>> list({
    required bool open,
    AlertType? type,
    int page = 1,
    int perPage = 20,
  }) async =>
      Paginated.fromJson(
          await _api.get('/alerts', query: {
            'status': open ? 'open' : 'reviewed',
            'type': type?.apiValue,
            'page': page,
            'per_page': perPage,
          }),
          AdminAlert.fromJson);

  @override
  Future<void> review(int id) => _api.post('/alerts/$id/review');
}

class AlertsMockRepository implements AlertsRepository {
  AlertsMockRepository(this._db);
  final MockDb _db;

  @override
  Future<Paginated<AdminAlert>> list({
    required bool open,
    AlertType? type,
    int page = 1,
    int perPage = 20,
  }) async {
    await _db.delay();
    final rows = _db.alerts
        .where((a) =>
            (a['reviewed_at'] == null) == open &&
            (type == null || a['alert_type'] == type.apiValue))
        .toList()
      ..sort((a, b) => (b['created_at'] as String).compareTo(a['created_at'] as String));
    return Paginated.fromJson(_db.pageOf(rows, page, perPage), AdminAlert.fromJson);
  }

  @override
  Future<void> review(int id) async {
    await _db.delay();
    _db.byId(_db.alerts, id, 'Alert')
      ..['reviewed_at'] = toApiDateTime(DateTime.now())
      ..['reviewed_by'] = _db.currentUserRef;
  }
}
