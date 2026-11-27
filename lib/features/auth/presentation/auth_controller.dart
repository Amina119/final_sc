import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/session.dart';
import '../../../core/providers.dart';
import '../../../core/storage/cache_store.dart';
import '../../../core/storage/preferences_store.dart';
import '../data/auth_api_repository.dart';
import '../data/auth_mock_repository.dart';
import '../domain/auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  if (ref.watch(appConfigProvider).useMock) {
    return AuthMockRepository(ref.watch(mockDbProvider));
  }
  return AuthApiRepository(ref.watch(apiClientProvider));
});

final authControllerProvider = Provider<AuthController>((ref) => AuthController(
      ref.watch(authRepositoryProvider),
      ref.watch(sessionProvider.notifier),
      ref.watch(preferencesStoreProvider),
      ref.watch(cacheStoreProvider),
    ));

class AuthController {
  AuthController(this._repository, this._session, this._prefs, this._cache);

  final AuthRepository _repository;
  final Session _session;
  final PreferencesStore _prefs;
  final CacheStore _cache;

  String? get rememberedEmail => _prefs.rememberedEmail;

  Future<void> login({
    required String email,
    required String password,
    required bool rememberMe,
  }) async {
    final result = await _repository.login(email.trim(), password);
    await _prefs.setRememberedEmail(rememberMe ? email.trim() : null);
    await _session.start(
      token: result.accessToken,
      expiresAt: DateTime.now().add(result.expiresIn),
      user: result.user,
      persist: rememberMe,
    );
  }

  Future<void> logout() async {
    try {
      await _repository.logout();
    } catch (_) {
      // The local session is cleared even if the server is unreachable.
    }
    await _cache.clear();
    await _session.clear();
  }

  Future<void> updateProfile(String fullName) async {
    final user = await _repository.updateProfile(fullName: fullName);
    await _session.updateUser(user);
  }

  Future<void> changePassword(String current, String next) =>
      _repository.changePassword(currentPassword: current, newPassword: next);
}
