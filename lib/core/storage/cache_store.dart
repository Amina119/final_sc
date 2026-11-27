import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../utils/json.dart';

class CacheEntry {
  const CacheEntry(this.data, this.savedAt);
  final Object? data;
  final DateTime savedAt;
}

/// Small JSON cache for read-only offline viewing (dashboard, student list).
class CacheStore {
  CacheStore(this._prefs);

  static const _prefix = 'cache.';
  final SharedPreferences _prefs;

  Future<void> write(String key, Object? data) => _prefs.setString(
        '$_prefix$key',
        jsonEncode({
          'saved_at': DateTime.now().toIso8601String(),
          'data': data,
        }),
      );

  CacheEntry? read(String key) {
    final raw = _prefs.getString('$_prefix$key');
    if (raw == null) return null;
    try {
      final json = asJson(jsonDecode(raw));
      return CacheEntry(
          json['data'], asDateTime(json['saved_at']) ?? DateTime.now());
    } catch (_) {
      return null;
    }
  }

  Future<void> clear() async {
    for (final key in _prefs.getKeys().where((k) => k.startsWith(_prefix))) {
      await _prefs.remove(key);
    }
  }
}
