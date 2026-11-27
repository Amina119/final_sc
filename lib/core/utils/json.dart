typedef Json = Map<String, dynamic>;

Json asJson(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

Json? asJsonOrNull(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : null;

int asInt(Object? value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return num.tryParse(value)?.toInt() ?? fallback;
  return fallback;
}

int? asIntOrNull(Object? value) => value == null ? null : asInt(value);

double asDouble(Object? value, [double fallback = 0]) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? fallback;
  return fallback;
}

bool asBool(Object? value, [bool fallback = false]) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) return value.toLowerCase() == 'true';
  return fallback;
}

String asString(Object? value, [String fallback = '']) =>
    value == null ? fallback : value.toString();

String? asStringOrNull(Object? value) => value?.toString();

DateTime? asDateTime(Object? value) =>
    value is String && value.isNotEmpty ? DateTime.tryParse(value) : null;

List<T> asList<T>(Object? value, T Function(Json json) parse) => value is List
    ? value
        .whereType<Map>()
        .map((e) => parse(Map<String, dynamic>.from(e)))
        .toList()
    : <T>[];

List<String> asStringList(Object? value) =>
    value is List ? value.map((e) => e.toString()).toList() : const <String>[];

String _two(int n) => n.toString().padLeft(2, '0');

/// `YYYY-MM-DD` as expected by the API.
String toApiDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';

/// `YYYY-MM-DDTHH:MM:SS` as expected by the API.
String toApiDateTime(DateTime d) =>
    '${toApiDate(d)}T${_two(d.hour)}:${_two(d.minute)}:${_two(d.second)}';

/// `YYYY-MM` as expected by the campus-days endpoint.
String toApiMonth(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}';

/// Removes null / empty values so they are not sent as query parameters.
Map<String, dynamic> cleanQuery(Map<String, dynamic> query) => {
      for (final e in query.entries)
        if (e.value != null && e.value.toString().isNotEmpty) e.key: e.value,
    };
