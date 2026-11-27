import '../../../core/auth/admin_user.dart';
import '../../../core/utils/json.dart';

class LoginResult {
  const LoginResult({
    required this.accessToken,
    required this.expiresIn,
    required this.user,
  });

  factory LoginResult.fromJson(Json json) => LoginResult(
        accessToken: asString(json['access_token']),
        expiresIn: Duration(seconds: asInt(json['expires_in'], 28800)),
        user: AdminUser.fromJson(asJson(json['user'])),
      );

  final String accessToken;
  final Duration expiresIn;
  final AdminUser user;
}
