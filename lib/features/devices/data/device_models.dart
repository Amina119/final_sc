import '../../../core/models/refs.dart';
import '../../../core/utils/json.dart';

class Device {
  const Device({
    required this.id,
    required this.deviceCode,
    required this.deviceType,
    required this.mode,
    this.group,
    this.isActive = true,
    this.lastSyncAt,
    this.isOnline = false,
  });

  factory Device.fromJson(Json json) => Device(
        id: asInt(json['id']),
        deviceCode: asString(json['device_code']),
        deviceType: asString(json['device_type']),
        mode: asString(json['mode']),
        group: GroupRef.maybe(json['group']),
        isActive: asBool(json['is_active'], true),
        lastSyncAt: asDateTime(json['last_sync_at']),
        isOnline: asBool(json['is_online']),
      );

  final int id;
  final String deviceCode;
  final String deviceType;
  final String mode;
  final GroupRef? group;
  final bool isActive;
  final DateTime? lastSyncAt;
  final bool isOnline;

  static const types = ['gate', 'attendance', 'admin'];

  /// Modes listed in the API contract for each device type.
  static List<String> modesFor(String type) => switch (type) {
        'gate' => const ['gate'],
        'attendance' => const ['attendance', 'exam'],
        'admin' => const ['registration', 'exam'],
        _ => const [],
      };

  List<String> get availableModes => modesFor(deviceType);
}

class DeviceCreated {
  const DeviceCreated({
    required this.id,
    required this.deviceCode,
    required this.apiKey,
  });

  factory DeviceCreated.fromJson(Json json) => DeviceCreated(
        id: asInt(json['id']),
        deviceCode: asString(json['device_code']),
        apiKey: asString(json['api_key']),
      );

  final int id;
  final String deviceCode;
  final String apiKey;
}

class SyncRequestResult {
  const SyncRequestResult({required this.requested, this.requestedAt});

  factory SyncRequestResult.fromJson(Json json) => SyncRequestResult(
        requested: asInt(json['requested']),
        requestedAt: asDateTime(json['requested_at']),
      );

  final int requested;
  final DateTime? requestedAt;
}
