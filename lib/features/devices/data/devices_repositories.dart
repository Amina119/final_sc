import '../../../core/mock/mock_db.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/json.dart';
import '../domain/devices_repository.dart';
import 'device_models.dart';

class DevicesApiRepository implements DevicesRepository {
  DevicesApiRepository(this._api);
  final ApiClient _api;

  @override
  Future<List<Device>> list() async =>
      asList(await _api.get('/devices'), Device.fromJson);

  @override
  Future<DeviceCreated> register({
    required String deviceCode,
    required String deviceType,
    int? groupId,
  }) async =>
      DeviceCreated.fromJson(asJson(await _api.post('/devices', body: {
        'device_code': deviceCode,
        'device_type': deviceType,
        'group_id': groupId,
      })));

  @override
  Future<void> update(int id, {int? groupId, required bool isActive}) =>
      _api.put('/devices/$id', body: {'group_id': groupId, 'is_active': isActive});

  @override
  Future<void> setMode(int id, String mode) =>
      _api.post('/devices/$id/mode', body: {'mode': mode});

  @override
  Future<String> regenerateKey(int id) async =>
      asString(asJson(await _api.post('/devices/$id/regenerate-key'))['api_key']);

  @override
  Future<void> revoke(int id) => _api.post('/devices/$id/revoke');

  @override
  Future<SyncRequestResult> syncNow({List<int>? deviceIds}) async =>
      SyncRequestResult.fromJson(asJson(await _api.post('/devices/sync-now',
          body: deviceIds == null ? {'all': true} : {'device_ids': deviceIds})));
}

class DevicesMockRepository implements DevicesRepository {
  DevicesMockRepository(this._db);
  final MockDb _db;

  String _newKey() => 'dk_live_${_db.randomHex(24).toLowerCase()}';

  @override
  Future<List<Device>> list() async {
    await _db.delay();
    return asList(_db.devices, Device.fromJson);
  }

  @override
  Future<DeviceCreated> register({
    required String deviceCode,
    required String deviceType,
    int? groupId,
  }) async {
    await _db.delay();
    if (_db.devices.any((d) => d['device_code'] == deviceCode)) {
      _db.conflict('Device code already exists', {'device_code': 'already exists'});
    }
    final id = _db.nextId();
    final device = {
      'id': id,
      'device_code': deviceCode,
      'device_type': deviceType,
      'mode': Device.modesFor(deviceType).first,
      'group': groupId == null ? null : _db.groupRef(groupId),
      'is_active': true,
      'last_sync_at': null,
      'is_online': false,
    };
    _db.devices.add(device);
    return DeviceCreated.fromJson({...device, 'api_key': _newKey()});
  }

  @override
  Future<void> update(int id, {int? groupId, required bool isActive}) async {
    await _db.delay();
    _db.byId(_db.devices, id, 'Device').addAll({
      'group': groupId == null ? null : _db.groupRef(groupId),
      'is_active': isActive,
    });
  }

  @override
  Future<void> setMode(int id, String mode) async {
    await _db.delay();
    final device = _db.byId(_db.devices, id, 'Device');
    if (!Device.modesFor(device['device_type'] as String).contains(mode)) {
      _db.businessRule('Mode $mode not allowed for this device');
    }
    device['mode'] = mode;
  }

  @override
  Future<String> regenerateKey(int id) async {
    await _db.delay();
    _db.byId(_db.devices, id, 'Device');
    return _newKey();
  }

  @override
  Future<void> revoke(int id) async {
    await _db.delay();
    _db.byId(_db.devices, id, 'Device')['is_active'] = false;
  }

  @override
  Future<SyncRequestResult> syncNow({List<int>? deviceIds}) async {
    await _db.delay();
    final targets = _db.devices.where((d) =>
        d['is_active'] == true && (deviceIds == null || deviceIds.contains(d['id'])));
    final now = DateTime.now();
    for (final d in targets.where((d) => d['is_online'] == true)) {
      d['last_sync_at'] = toApiDateTime(now);
    }
    return SyncRequestResult.fromJson(
        {'requested': targets.length, 'requested_at': toApiDateTime(now)});
  }
}
