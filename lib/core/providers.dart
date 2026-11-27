import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth/session.dart';
import 'config/app_config.dart';
import 'mock/mock_db.dart';
import 'network/api_client.dart';
import 'storage/cache_store.dart';
import 'storage/preferences_store.dart';
import 'storage/token_storage.dart';

final appConfigProvider =
    Provider<AppConfig>((ref) => AppConfig.fromEnvironment());

/// Overridden in `main()` with the loaded instance.
final sharedPreferencesProvider = Provider<SharedPreferences>(
    (ref) => throw UnimplementedError('sharedPreferencesProvider not set'));

final preferencesStoreProvider = Provider<PreferencesStore>(
    (ref) => PreferencesStore(ref.watch(sharedPreferencesProvider)));

final cacheStoreProvider =
    Provider<CacheStore>((ref) => CacheStore(ref.watch(sharedPreferencesProvider)));

final tokenStorageProvider =
    Provider<TokenStorage>((ref) => SecureTokenStorage());

final sessionProvider = ChangeNotifierProvider<Session>(
    (ref) => Session(ref.watch(tokenStorageProvider)));

final apiClientProvider = Provider<ApiClient>((ref) => DioApiClient(
      config: ref.watch(appConfigProvider),
      session: ref.watch(sessionProvider.notifier),
    ));

/// In-memory fake backend used when `USE_MOCK=true`.
final mockDbProvider = Provider<MockDb>((ref) => MockDb());

/// `true` when the device has a network connection.
final connectivityProvider = StreamProvider<bool>((ref) async* {
  final connectivity = Connectivity();
  bool online(List<ConnectivityResult> r) =>
      r.any((c) => c != ConnectivityResult.none);
  yield online(await connectivity.checkConnectivity());
  yield* connectivity.onConnectivityChanged.map(online);
});
