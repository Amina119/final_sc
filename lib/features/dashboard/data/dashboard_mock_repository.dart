import '../../../core/mock/mock_db.dart';
import '../../../core/utils/json.dart';
import '../domain/dashboard_repository.dart';
import 'dashboard_models.dart';

class DashboardMockRepository implements DashboardRepository {
  DashboardMockRepository(this._db);
  final MockDb _db;

  @override
  Future<DashboardSummary> fetch() async {
    await _db.delay();
    final ok = _db.students.where((s) => _db.feeStatusOf(s) == 'OK').length;
    final today = toApiDate(_db.today);
    return DashboardSummary.fromJson({
      'date': today,
      'students_total': _db.students.length,
      'students_ok': ok,
      'students_not_ok': _db.students.length - ok,
      'campus_entries_today': (_db.students.length * 0.8).round(),
      'manual_entries_today': 3,
      'attendance_sessions_today':
          _db.sessions.where((s) => s['session_date'] == today).length,
      'open_alerts': _db.alerts.where((a) => a['reviewed_at'] == null).length,
      'devices': [
        for (final d in _db.devices)
          {
            'id': d['id'],
            'device_code': d['device_code'],
            'device_type': d['device_type'],
            'last_sync_at': d['last_sync_at'],
            'is_online': d['is_online'],
          },
      ],
    });
  }
}
