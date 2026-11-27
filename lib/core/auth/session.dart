import 'dart:async';

import 'package:flutter/foundation.dart';

import '../storage/token_storage.dart';
import 'admin_user.dart';
import 'permissions.dart';

/// Holds the current JWT and user. Notifies listeners (router, drawer)
/// on login, logout and session expiry.
class Session extends ChangeNotifier {
  Session(this._storage);

  final TokenStorage _storage;
  String? _token;
  DateTime? _expiresAt;
  AdminUser? _user;
  bool _persisted = false;
  bool _expiredNotice = false;
  Timer? _expiryTimer;

  String? get token => _token;
  AdminUser? get user => _user;

  bool get isTokenExpired =>
      _expiresAt != null && !DateTime.now().isBefore(_expiresAt!);

  bool get isAuthenticated =>
      _token != null && _user != null && !isTokenExpired;

  /// True once after the session expired, so the login screen can say so.
  bool get expiredNotice => _expiredNotice;

  bool can(Permission permission) => _user?.role.can(permission) ?? false;

  Future<void> restore() async {
    final stored = await _storage.read();
    if (stored == null) return;
    if (stored.expiresAt.isAfter(DateTime.now())) {
      _set(stored.token, stored.expiresAt, stored.user);
      _persisted = true;
    } else {
      await _storage.clear();
    }
  }

  /// [persist] = "remember me": keep the token in secure storage across
  /// restarts. Otherwise it only lives in memory.
  Future<void> start({
    required String token,
    required DateTime expiresAt,
    required AdminUser user,
    required bool persist,
  }) async {
    _set(token, expiresAt, user);
    _expiredNotice = false;
    _persisted = persist;
    if (persist) {
      await _storage.write(
          StoredSession(token: token, expiresAt: expiresAt, user: user));
    } else {
      await _storage.clear();
    }
    notifyListeners();
  }

  Future<void> updateUser(AdminUser user) async {
    _user = user;
    if (_persisted && _token != null && _expiresAt != null) {
      await _storage.write(
          StoredSession(token: _token!, expiresAt: _expiresAt!, user: user));
    }
    notifyListeners();
  }

  Future<void> clear() async {
    _reset();
    notifyListeners();
    await _storage.clear();
  }

  /// Called on HTTP 401 or when the token lifetime ends.
  Future<void> expire() async {
    if (_token == null) return;
    _reset();
    _expiredNotice = true;
    notifyListeners();
    await _storage.clear();
  }

  void dismissExpiredNotice() => _expiredNotice = false;

  void _set(String token, DateTime expiresAt, AdminUser user) {
    _token = token;
    _expiresAt = expiresAt;
    _user = user;
    _expiryTimer?.cancel();
    final remaining = expiresAt.difference(DateTime.now());
    _expiryTimer = Timer(remaining.isNegative ? Duration.zero : remaining, expire);
  }

  void _reset() {
    _expiryTimer?.cancel();
    _expiryTimer = null;
    _token = null;
    _expiresAt = null;
    _user = null;
    _persisted = false;
  }

  @override
  void dispose() {
    _expiryTimer?.cancel();
    super.dispose();
  }
}
