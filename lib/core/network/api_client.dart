import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../auth/session.dart';
import '../config/app_config.dart';
import '../utils/json.dart';
import 'api_exception.dart';

class DownloadedFile {
  const DownloadedFile({required this.fileName, required this.bytes});
  final String fileName;
  final Uint8List bytes;
}

/// Thin HTTP layer over `{BASE_URL}/api/v1`. Throws [ApiException].
abstract class ApiClient {
  Future<dynamic> get(String path, {Map<String, dynamic>? query});
  Future<dynamic> post(String path, {Object? body});
  Future<dynamic> put(String path, {Object? body});
  Future<dynamic> patch(String path, {Object? body});
  Future<dynamic> delete(String path);
  Future<dynamic> upload(
    String path, {
    required Map<String, String> fields,
    required String fileField,
    required List<int> bytes,
    required String fileName,
  });
  Future<DownloadedFile> download(
    String path, {
    Map<String, dynamic>? query,
    required String fallbackFileName,
  });
}

class DioApiClient implements ApiClient {
  DioApiClient({required AppConfig config, required Session session, Dio? dio})
      : _session = session,
        _dio = dio ??
            Dio(BaseOptions(
              baseUrl: config.apiBaseUrl,
              connectTimeout: const Duration(seconds: 15),
              sendTimeout: const Duration(seconds: 60),
              receiveTimeout: const Duration(seconds: 30),
              headers: {'Accept': 'application/json'},
            )) {
    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) {
        final token = _session.token;
        if (token != null) options.headers['Authorization'] = 'Bearer $token';
        handler.next(options);
      },
      onError: (error, handler) {
        final isLogin = error.requestOptions.path.endsWith('/auth/login');
        if (error.response?.statusCode == 401 && !isLogin) _session.expire();
        handler.next(error);
      },
    ));
  }

  final Dio _dio;
  final Session _session;

  Future<dynamic> _send(Future<Response<dynamic>> Function() request) async {
    if (_session.token != null && _session.isTokenExpired) {
      await _session.expire();
      throw const ApiException(kind: ApiErrorKind.unauthorized, statusCode: 401);
    }
    try {
      final response = await request();
      return response.data;
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) => _send(
      () => _dio.get(path, queryParameters: cleanQuery(query ?? const {})));

  @override
  Future<dynamic> post(String path, {Object? body}) =>
      _send(() => _dio.post(path, data: body));

  @override
  Future<dynamic> put(String path, {Object? body}) =>
      _send(() => _dio.put(path, data: body));

  @override
  Future<dynamic> patch(String path, {Object? body}) =>
      _send(() => _dio.patch(path, data: body));

  @override
  Future<dynamic> delete(String path) => _send(() => _dio.delete(path));

  @override
  Future<dynamic> upload(
    String path, {
    required Map<String, String> fields,
    required String fileField,
    required List<int> bytes,
    required String fileName,
  }) =>
      _send(() => _dio.post(
            path,
            data: FormData.fromMap({
              ...fields,
              fileField: MultipartFile.fromBytes(bytes, filename: fileName),
            }),
          ));

  @override
  Future<DownloadedFile> download(
    String path, {
    Map<String, dynamic>? query,
    required String fallbackFileName,
  }) async {
    if (_session.token != null && _session.isTokenExpired) {
      await _session.expire();
      throw const ApiException(kind: ApiErrorKind.unauthorized, statusCode: 401);
    }
    try {
      final response = await _dio.get<List<int>>(
        path,
        queryParameters: cleanQuery(query ?? const {}),
        options: Options(responseType: ResponseType.bytes),
      );
      return DownloadedFile(
        fileName: fileNameFromDisposition(
                response.headers.value('content-disposition')) ??
            fallbackFileName,
        bytes: Uint8List.fromList(response.data ?? const []),
      );
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }
}

/// Extracts `filename="x.xlsx"` from a Content-Disposition header.
String? fileNameFromDisposition(String? header) {
  if (header == null) return null;
  final match = RegExp(r'''filename\*?=(?:UTF-8'')?"?([^";]+)"?''',
          caseSensitive: false)
      .firstMatch(header);
  return match?.group(1)?.trim();
}
