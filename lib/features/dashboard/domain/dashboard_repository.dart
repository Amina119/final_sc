import '../data/dashboard_models.dart';

abstract class DashboardRepository {
  /// Falls back to the last cached dashboard when offline.
  Future<DashboardSummary> fetch();
}
