import '../../../core/auth/admin_user.dart';
import '../data/auth_models.dart';

abstract class AuthRepository {
  Future<LoginResult> login(String email, String password);
  Future<void> logout();
  Future<AdminUser> me();
  Future<AdminUser> updateProfile({required String fullName});
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  });
}
