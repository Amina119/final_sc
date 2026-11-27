import '../data/device_models.dart';

abstract class DevicesRepository {
  Future<List<Device>> list();

  /// The returned API key is shown only once.
  Future<DeviceCreated> register({
    required String deviceCode,
    required String deviceType,
    int? groupId,
  });
  Future<void> update(int id, {int? groupId, required bool isActive});

  /// Applied by the device at its next sync.
  Future<void> setMode(int id, String mode);
  Future<String> regenerateKey(int id);
  Future<void> revoke(int id);

  /// [deviceIds] null means all devices.
  Future<SyncRequestResult> syncNow({List<int>? deviceIds});
}
