import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:final_sc/core/auth/admin_user.dart';
import 'package:final_sc/core/auth/session.dart';
import 'package:final_sc/core/config/app_config.dart';
import 'package:final_sc/core/network/api_client.dart';
import 'package:final_sc/core/network/api_exception.dart';
import 'package:final_sc/core/network/paginated.dart';
import 'package:final_sc/core/storage/token_storage.dart';
import 'package:final_sc/core/utils/formatters.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.status, this.body);
  final int status;
  final Object body;
  RequestOptions? lastRequest;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream,
      Future<void>? cancelFuture) async {
    lastRequest = options;
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('formatters', () {
    test('formatMoney uses FCFA with space thousands separators', () {
      expect(formatMoney(150000), '150 000 FCFA');
      expect(formatMoney(1250000), '1 250 000 FCFA');
      expect(formatMoney(500), '500 FCFA');
      expect(formatMoney(0), '0 FCFA');
    });

    test('formatDate uses DD/MM/YYYY', () {
      expect(formatDate(DateTime(2026, 3, 5)), '05/03/2026');
      expect(formatDate(null), '-');
    });

    test('academic year switches in September', () {
      expect(currentAcademicYear(DateTime(2026, 8, 31)), '2025-2026');
      expect(currentAcademicYear(DateTime(2026, 9, 1)), '2026-2027');
    });
  });

  group('Paginated', () {
    test('parses the API envelope', () {
      final page = Paginated.fromJson(
        {'items': [{'v': 1}, {'v': 2}], 'page': 1, 'per_page': 2, 'total': 5, 'pages': 3},
        (j) => j['v'] as int,
      );
      expect(page.items, [1, 2]);
      expect(page.hasMore, isTrue);
    });

    test('accepts a plain array as a single page', () {
      final page = Paginated.fromJson([{'v': 1}], (j) => j['v'] as int);
      expect(page.items, [1]);
      expect(page.hasMore, isFalse);
    });
  });

  group('ApiException', () {
    test('maps the error envelope and status codes', () {
      final e = ApiException.fromStatus(409, {
        'error': {
          'code': 'CONFLICT',
          'message': 'Matricule already exists',
          'fields': {'matricule': 'already exists'},
        },
      });
      expect(e.kind, ApiErrorKind.conflict);
      expect(e.message, 'Matricule already exists');
      expect(e.fields['matricule'], 'already exists');
      expect(ApiException.fromStatus(422, null).kind, ApiErrorKind.businessRule);
      expect(ApiException.fromStatus(503, null).kind, ApiErrorKind.server);
    });

    test('connection errors are network errors', () {
      final e = ApiException.fromDio(DioException.connectionError(
          requestOptions: RequestOptions(path: '/x'), reason: 'down'));
      expect(e.isNetwork, isTrue);
    });
  });

  test('fileNameFromDisposition reads the server file name', () {
    expect(fileNameFromDisposition('attachment; filename="overdue-fees_2026-11-27.xlsx"'),
        'overdue-fees_2026-11-27.xlsx');
    expect(fileNameFromDisposition(null), isNull);
  });

  group('DioApiClient', () {
    const config = AppConfig(environment: 'test', baseUrl: 'https://api.test', useMock: false);
    const user = AdminUser(id: 1, fullName: 'A', email: 'a@b.c', role: AdminRole.finance);

    Future<Session> loggedIn() async {
      final session = Session(InMemoryTokenStorage());
      await session.start(
          token: 'jwt', expiresAt: DateTime.now().add(const Duration(hours: 8)), user: user,
          persist: false);
      return session;
    }

    test('sends the bearer token', () async {
      final session = await loggedIn();
      final adapter = _FakeAdapter(200, {'ok': true});
      final dio = Dio(BaseOptions(baseUrl: config.apiBaseUrl))..httpClientAdapter = adapter;
      await DioApiClient(config: config, session: session, dio: dio).get('/dashboard');
      expect(adapter.lastRequest!.headers['Authorization'], 'Bearer jwt');
      expect(adapter.lastRequest!.uri.toString(), 'https://api.test/api/v1/dashboard');
      session.dispose();
    });

    test('a 401 expires the session', () async {
      final session = await loggedIn();
      final dio = Dio(BaseOptions(baseUrl: config.apiBaseUrl))
        ..httpClientAdapter = _FakeAdapter(401, {
          'error': {'code': 'UNAUTHORIZED', 'message': 'expired'},
        });
      final client = DioApiClient(config: config, session: session, dio: dio);
      await expectLater(
        client.get('/students'),
        throwsA(isA<ApiException>().having((e) => e.kind, 'kind', ApiErrorKind.unauthorized)),
      );
      expect(session.isAuthenticated, isFalse);
      expect(session.expiredNotice, isTrue);
      session.dispose();
    });
  });
}
