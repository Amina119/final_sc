import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../auth/admin_user.dart';
import '../utils/json.dart';

class StoredSession {
  const StoredSession({
    required this.token,
    required this.expiresAt,
    required this.user,
  });

  factory StoredSession.fromJson(Json json) => StoredSession(
        token: asString(json['token']),
        expiresAt: asDateTime(json['expires_at']) ?? DateTime(1970),
        user: AdminUser.fromJson(asJson(json['user'])),
      );

  final String token;
  final DateTime expiresAt;
  final AdminUser user;

  Json toJson() => {
        'token': token,
        'expires_at': expiresAt.toIso8601String(),
        'user': user.toJson(),
      };
}

abstract class TokenStorage {
  Future<StoredSession?> read();
  Future<void> write(StoredSession session);
  Future<void> clear();
}

/// Keeps the JWT in the platform keystore (Android Keystore / iOS Keychain).
class SecureTokenStorage implements TokenStorage {
  SecureTokenStorage([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'auth_session';
  final FlutterSecureStorage _storage;

  @override
  Future<StoredSession?> read() async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null) return null;
      return StoredSession.fromJson(asJson(jsonDecode(raw)));
    } catch (_) {
      await clear();
      return null;
    }
  }

  @override
  Future<void> write(StoredSession session) =>
      _storage.write(key: _key, value: jsonEncode(session.toJson()));

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

class InMemoryTokenStorage implements TokenStorage {
  StoredSession? _session;

  @override
  Future<StoredSession?> read() async => _session;

  @override
  Future<void> write(StoredSession session) async => _session = session;

  @override
  Future<void> clear() async => _session = null;
}
