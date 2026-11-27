import '../../../core/utils/json.dart';

class DeviceSyncInfo {
  const DeviceSyncInfo({
    required this.id,
    required this.deviceCode,
    required this.deviceType,
    required this.lastSyncAt,
    required this.isOnline,
  });

  factory DeviceSyncInfo.fromJson(Json json) => DeviceSyncInfo(
        id: asInt(json['id']),
        deviceCode: asString(json['device_code']),
        deviceType: asString(json['device_type']),
        lastSyncAt: asDateTime(json['last_sync_at']),
        isOnline: asBool(json['is_online']),
      );

  final int id;
  final String deviceCode;
  final String deviceType;
  final DateTime? lastSyncAt;
  final bool isOnline;
}

class DashboardSummary {
  const DashboardSummary({
    required this.date,
    required this.studentsTotal,
    required this.studentsOk,
    required this.studentsNotOk,
    required this.campusEntriesToday,
    required this.manualEntriesToday,
    required this.attendanceSessionsToday,
    required this.openAlerts,
    required this.devices,
    this.cachedAt,
  });

  factory DashboardSummary.fromJson(Json json, {DateTime? cachedAt}) =>
      DashboardSummary(
        date: asDateTime(json['date']),
        studentsTotal: asInt(json['students_total']),
        studentsOk: asInt(json['students_ok']),
        studentsNotOk: asInt(json['students_not_ok']),
        campusEntriesToday: asInt(json['campus_entries_today']),
        manualEntriesToday: asInt(json['manual_entries_today']),
        attendanceSessionsToday: asInt(json['attendance_sessions_today']),
        openAlerts: asInt(json['open_alerts']),
        devices: asList(json['devices'], DeviceSyncInfo.fromJson),
        cachedAt: cachedAt,
      );

  final DateTime? date;
  final int studentsTotal;
  final int studentsOk;
  final int studentsNotOk;
  final int campusEntriesToday;
  final int manualEntriesToday;
  final int attendanceSessionsToday;
  final int openAlerts;
  final List<DeviceSyncInfo> devices;

  /// Set when shown from the offline cache.
  final DateTime? cachedAt;
}
