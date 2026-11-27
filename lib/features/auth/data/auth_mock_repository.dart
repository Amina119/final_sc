import '../../../core/auth/admin_user.dart';
import '../../../core/mock/mock_db.dart';
import '../../../core/network/api_exception.dart';
import '../domain/auth_repository.dart';
import 'auth_models.dart';

/// Mock accounts: admin@school.cm, finance@school.cm, academic@school.cm
/// with password `password` (mock mode only).
class AuthMockRepository implements AuthRepository {
  AuthMockRepository(this._db);
  final MockDb _db;
  static const _mockPassword = 'password';
  int? _currentUserId;

  @override
  Future<LoginResult> login(String email, String password) async {
    await _db.delay();
    final user = _db.users
        .where((u) => u['email'] == email.trim().toLowerCase())
        .firstOrNull;
    if (user == null || password != _mockPassword) {
      throw const ApiException(
        kind: ApiErrorKind.unauthorized,
        statusCode: 401,
        code: 'UNAUTHORIZED',
        message: 'Invalid email or password',
      );
    }
    _currentUserId = user['id'] as int;
    _db.currentUserId = _currentUserId!;
    return LoginResult.fromJson({
      'access_token': 'mock-token-${user['id']}',
      'expires_in': 28800,
      'user': user,
    });
  }

  @override
  Future<void> logout() => _db.delay();

  @override
  Future<AdminUser> me() async {
    await _db.delay();
    return AdminUser.fromJson(_db.byId(_db.users, _currentUserId ?? 1, 'User'));
  }

  @override
  Future<AdminUser> updateProfile({required String fullName}) async {
    await _db.delay();
    final user = _db.byId(_db.users, _currentUserId ?? 1, 'User');
    user['full_name'] = fullName;
    return AdminUser.fromJson(user);
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _db.delay();
    if (currentPassword != _mockPassword) {
      throw const ApiException(
        kind: ApiErrorKind.validation,
        statusCode: 400,
        code: 'VALIDATION_ERROR',
        message: 'Current password is incorrect',
        fields: {'current_password': 'incorrect'},
      );
    }
  }
}
