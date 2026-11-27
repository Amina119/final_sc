import 'package:final_sc/core/auth/session.dart';
import 'package:final_sc/core/mock/mock_db.dart';
import 'package:final_sc/core/network/api_client.dart';
import 'package:final_sc/core/network/api_exception.dart';
import 'package:final_sc/core/storage/cache_store.dart';
import 'package:final_sc/core/storage/preferences_store.dart';
import 'package:final_sc/core/storage/token_storage.dart';
import 'package:final_sc/features/auth/data/auth_mock_repository.dart';
import 'package:final_sc/features/auth/presentation/auth_controller.dart';
import 'package:final_sc/features/cards/data/card_models.dart';
import 'package:final_sc/features/cards/data/cards_repositories.dart';
import 'package:final_sc/features/dashboard/data/dashboard_api_repository.dart';
import 'package:final_sc/features/students/data/student_models.dart';
import 'package:final_sc/features/students/data/students_api_repository.dart';
import 'package:final_sc/features/students/data/students_mock_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MockApiClient extends Mock implements ApiClient {}

const _offline = ApiException(kind: ApiErrorKind.offline);

void main() {
  late MockApiClient api;
  late CacheStore cache;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    cache = CacheStore(await SharedPreferences.getInstance());
    api = MockApiClient();
  });

  group('StudentsApiRepository', () {
    final page = {
      'items': [
        {'id': 12, 'matricule': 'ICTU20241870', 'full_name': 'Student Name', 'fee_status': 'NOT_OK'},
      ],
      'page': 1,
      'per_page': 20,
      'total': 1,
      'pages': 1,
    };

    test('sends filters and pagination, parses the page', () async {
      when(() => api.get('/students', query: any(named: 'query'))).thenAnswer((_) async => page);
      final repo = StudentsApiRepository(api, cache);

      final result = await repo.list(
          const StudentFilters(search: 'ICTU', groupId: 4, feeStatus: FeeStatus.notOk));

      final query = verify(() => api.get('/students', query: captureAny(named: 'query')))
          .captured
          .single as Map<String, dynamic>;
      expect(query, containsPair('group_id', 4));
      expect(query, containsPair('fee_status', 'NOT_OK'));
      expect(query, containsPair('page', 1));
      expect(result.items.single.feeStatus, FeeStatus.notOk);
      expect(result.cachedAt, isNull);
    });

    test('offline: returns the last cached list, marked as cached', () async {
      final repo = StudentsApiRepository(api, cache);
      when(() => api.get('/students', query: any(named: 'query'))).thenAnswer((_) async => page);
      await repo.list(const StudentFilters());

      when(() => api.get('/students', query: any(named: 'query'))).thenThrow(_offline);
      final result = await repo.list(const StudentFilters());

      expect(result.items.single.matricule, 'ICTU20241870');
      expect(result.cachedAt, isNotNull);
      expect(result.hasMore, isFalse);
    });

    test('offline without cache, or server errors, are rethrown', () async {
      final repo = StudentsApiRepository(api, cache);
      when(() => api.get('/students', query: any(named: 'query'))).thenThrow(_offline);
      await expectLater(repo.list(const StudentFilters()), throwsA(isA<ApiException>()));

      when(() => api.get('/students/1')).thenThrow(
          const ApiException(kind: ApiErrorKind.forbidden, statusCode: 403));
      await expectLater(repo.get(1), throwsA(isA<ApiException>()));
    });
  });

  test('DashboardApiRepository falls back to the cached dashboard offline', () async {
    final repo = DashboardApiRepository(api, cache);
    when(() => api.get('/dashboard')).thenAnswer((_) async => {
          'date': '2026-11-27',
          'students_ok': 980,
          'students_not_ok': 220,
          'devices': [
            {'id': 1, 'device_code': 'GATE-01', 'device_type': 'gate', 'is_online': true},
          ],
        });
    await repo.fetch();

    when(() => api.get('/dashboard')).thenThrow(_offline);
    final cached = await repo.fetch();
    expect(cached.studentsOk, 980);
    expect(cached.devices.single.deviceCode, 'GATE-01');
    expect(cached.cachedAt, isNotNull);
  });

  group('AuthController', () {
    late TokenStorage storage;
    late Session session;
    late AuthController controller;

    setUp(() async {
      storage = InMemoryTokenStorage();
      session = Session(storage);
      controller = AuthController(
        AuthMockRepository(MockDb(latency: Duration.zero)),
        session,
        PreferencesStore(await SharedPreferences.getInstance()),
        cache,
      );
    });

    tearDown(() => session.dispose());

    test('remember me keeps the token in secure storage', () async {
      await controller.login(email: 'finance@school.cm', password: 'password', rememberMe: true);
      expect(session.isAuthenticated, isTrue);
      expect((await storage.read())!.user.email, 'finance@school.cm');
      expect(controller.rememberedEmail, 'finance@school.cm');
    });

    test('without remember me the token stays in memory only', () async {
      await controller.login(email: 'admin@school.cm', password: 'password', rememberMe: false);
      expect(session.isAuthenticated, isTrue);
      expect(await storage.read(), isNull);
    });

    test('logout clears session and offline cache', () async {
      await cache.write('dashboard', {'x': 1});
      await controller.login(email: 'admin@school.cm', password: 'password', rememberMe: true);
      await controller.logout();
      expect(session.isAuthenticated, isFalse);
      expect(await storage.read(), isNull);
      expect(cache.read('dashboard'), isNull);
    });
  });

  group('mock repositories', () {
    final db = MockDb(latency: Duration.zero);

    test('duplicate matricule is refused with 409', () async {
      final repo = StudentsMockRepository(db);
      final existing = db.students.first['matricule'] as String;
      await expectLater(
        repo.create(StudentInput(
            matricule: existing, fullName: 'Copy', levelId: 1, specialityId: 1, groupId: 1)),
        throwsA(isA<ApiException>().having((e) => e.kind, 'kind', ApiErrorKind.conflict)),
      );
    });

    test('card registration stays pending then completes', () async {
      final repo = CardsMockRepository(db);
      final started = await repo.startRegistration(studentId: 1, deviceId: 3);
      expect(started.status, RegistrationStatus.pending);
      var r = started;
      for (var i = 0; i < 3; i++) {
        r = await repo.registration(started.id);
      }
      expect(r.status, RegistrationStatus.completed);
      expect(r.cardUid, isNotEmpty);
    });
  });
}
