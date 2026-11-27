import 'dart:convert';

import 'package:dio/dio.dart';

import '../utils/json.dart';

enum ApiErrorKind {
  offline,
  timeout,
  unauthorized,
  forbidden,
  notFound,
  validation,
  conflict,
  businessRule,
  server,
  unknown,
}

/// Error raised by repositories. Mirrors the API error envelope:
/// `{ "error": { "code", "message", "fields" } }`.
class ApiException implements Exception {
  const ApiException({
    required this.kind,
    this.statusCode,
    this.code = '',
    this.message = '',
    this.fields = const {},
  });

  factory ApiException.fromStatus(int status, Object? body) {
    final error = asJson(asJson(_decodeBody(body))['error']);
    return ApiException(
      kind: _kindFor(status),
      statusCode: status,
      code: asString(error['code']),
      message: asString(error['message']),
      fields: asJson(error['fields'])
          .map((key, value) => MapEntry(key, value.toString())),
    );
  }

  factory ApiException.fromDio(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return const ApiException(kind: ApiErrorKind.timeout);
      case DioExceptionType.connectionError:
        return const ApiException(kind: ApiErrorKind.offline);
      case DioExceptionType.badResponse:
        return ApiException.fromStatus(
            e.response?.statusCode ?? 500, e.response?.data);
      case DioExceptionType.unknown:
        if (e.response == null) {
          return const ApiException(kind: ApiErrorKind.offline);
        }
        return ApiException(
            kind: ApiErrorKind.unknown, message: e.message ?? '');
      case DioExceptionType.badCertificate:
      case DioExceptionType.cancel:
        return ApiException(
            kind: ApiErrorKind.unknown, message: e.message ?? '');
    }
  }

  final ApiErrorKind kind;
  final int? statusCode;
  final String code;
  final String message;
  final Map<String, String> fields;

  /// True when the request never reached the server (use cached data).
  bool get isNetwork =>
      kind == ApiErrorKind.offline || kind == ApiErrorKind.timeout;

  static ApiErrorKind _kindFor(int status) => switch (status) {
        400 => ApiErrorKind.validation,
        401 => ApiErrorKind.unauthorized,
        403 => ApiErrorKind.forbidden,
        404 => ApiErrorKind.notFound,
        409 => ApiErrorKind.conflict,
        422 => ApiErrorKind.businessRule,
        >= 500 => ApiErrorKind.server,
        _ => ApiErrorKind.unknown,
      };

  static Object? _decodeBody(Object? body) {
    if (body is List<int>) {
      try {
        return jsonDecode(utf8.decode(body));
      } catch (_) {
        return null;
      }
    }
    if (body is String) {
      try {
        return jsonDecode(body);
      } catch (_) {
        return null;
      }
    }
    return body;
  }

  @override
  String toString() => 'ApiException($kind, $statusCode, $code, $message)';
}
