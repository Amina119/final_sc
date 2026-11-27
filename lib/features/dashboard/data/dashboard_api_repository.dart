import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/storage/cache_store.dart';
import '../../../core/utils/json.dart';
import '../domain/dashboard_repository.dart';
import 'dashboard_models.dart';

class DashboardApiRepository implements DashboardRepository {
  DashboardApiRepository(this._api, this._cache);
  final ApiClient _api;
  final CacheStore _cache;
  static const cacheKey = 'dashboard';

  @override
  Future<DashboardSummary> fetch() async {
    try {
      final json = await _api.get('/dashboard');
      await _cache.write(cacheKey, json);
      return DashboardSummary.fromJson(asJson(json));
    } on ApiException catch (e) {
      final cached = e.isNetwork ? _cache.read(cacheKey) : null;
      if (cached == null) rethrow;
      return DashboardSummary.fromJson(asJson(cached.data),
          cachedAt: cached.savedAt);
    }
  }
}
