import '../../../core/network/paginated.dart';
import '../data/alert_models.dart';

abstract class AlertsRepository {
  /// [open] true = open alerts, false = reviewed.
  Future<Paginated<AdminAlert>> list({
    required bool open,
    AlertType? type,
    int page = 1,
    int perPage = 20,
  });
  Future<void> review(int id);
}
