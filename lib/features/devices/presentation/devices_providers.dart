import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../data/device_models.dart';
import '../data/devices_repositories.dart';
import '../domain/devices_repository.dart';

final devicesRepositoryProvider = Provider<DevicesRepository>((ref) {
  if (ref.watch(appConfigProvider).useMock) {
    return DevicesMockRepository(ref.watch(mockDbProvider));
  }
  return DevicesApiRepository(ref.watch(apiClientProvider));
});

final devicesProvider = FutureProvider.autoDispose<List<Device>>(
    (ref) => ref.watch(devicesRepositoryProvider).list());
