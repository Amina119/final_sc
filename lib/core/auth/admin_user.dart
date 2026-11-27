import '../utils/json.dart';

enum AdminRole {
  superAdmin('super_admin'),
  finance('finance'),
  academic('academic');

  const AdminRole(this.apiValue);
  final String apiValue;

  static AdminRole fromApi(String? value) => AdminRole.values.firstWhere(
        (r) => r.apiValue == value,
        orElse: () => throw FormatException('Unknown role: $value'),
      );
}

class AdminUser {
  const AdminUser({
    required this.id,
    required this.fullName,
    required this.email,
    required this.role,
  });

  factory AdminUser.fromJson(Json json) => AdminUser(
        id: asInt(json['id']),
        fullName: asString(json['full_name']),
        email: asString(json['email']),
        role: AdminRole.fromApi(asStringOrNull(json['role'])),
      );

  final int id;
  final String fullName;
  final String email;
  final AdminRole role;

  Json toJson() => {
        'id': id,
        'full_name': fullName,
        'email': email,
        'role': role.apiValue,
      };

  AdminUser copyWith({String? fullName}) => AdminUser(
        id: id,
        fullName: fullName ?? this.fullName,
        email: email,
        role: role,
      );
}
