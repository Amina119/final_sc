import '../../../core/auth/admin_user.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/json.dart';
import '../domain/auth_repository.dart';
import 'auth_models.dart';

class AuthApiRepository implements AuthRepository {
  AuthApiRepository(this._api);
  final ApiClient _api;

  @override
  Future<LoginResult> login(String email, String password) async =>
      LoginResult.fromJson(asJson(await _api.post('/auth/login',
          body: {'email': email, 'password': password})));

  @override
  Future<void> logout() async => _api.post('/auth/logout');

  @override
  Future<AdminUser> me() async =>
      AdminUser.fromJson(asJson(await _api.get('/auth/me')));

  @override
  Future<AdminUser> updateProfile({required String fullName}) async {
    final json = asJson(await _api.patch('/auth/me', body: {'full_name': fullName}));
    return json.containsKey('id') ? AdminUser.fromJson(json) : me();
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async =>
      _api.post('/auth/change-password', body: {
        'current_password': currentPassword,
        'new_password': newPassword,
      });
}
