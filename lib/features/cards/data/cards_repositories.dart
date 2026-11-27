import '../../../core/mock/mock_db.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/json.dart';
import '../../students/data/student_models.dart';
import '../domain/cards_repository.dart';
import 'card_models.dart';

class CardsApiRepository implements CardsRepository {
  CardsApiRepository(this._api);
  final ApiClient _api;

  @override
  Future<StudentCard> disable(int cardId, {required String reason}) async =>
      StudentCard.fromJson(asJson(
          await _api.post('/cards/$cardId/disable', body: {'reason': reason})));

  @override
  Future<CardRegistration> startRegistration({
    required int studentId,
    required int deviceId,
  }) async =>
      CardRegistration.fromJson(asJson(await _api.post('/card-registrations',
          body: {'student_id': studentId, 'device_id': deviceId})));

  @override
  Future<CardRegistration> registration(int id) async =>
      CardRegistration.fromJson(
          asJson(await _api.get('/card-registrations/$id')));
}

class CardsMockRepository implements CardsRepository {
  CardsMockRepository(this._db);
  final MockDb _db;

  @override
  Future<StudentCard> disable(int cardId, {required String reason}) async {
    await _db.delay();
    final card = _db.byId(_db.cards, cardId, 'Card');
    card
      ..['status'] = 'disabled'
      ..['disabled_at'] = toApiDateTime(DateTime.now())
      ..['disabled_reason'] = reason;
    return StudentCard.fromJson(_db.cardJson(card));
  }

  @override
  Future<CardRegistration> startRegistration({
    required int studentId,
    required int deviceId,
  }) async {
    await _db.delay();
    _db.byId(_db.students, studentId, 'Student');
    _db.byId(_db.devices, deviceId, 'Device');
    final id = _db.nextId();
    final Json registration = {
      'id': id,
      'status': 'pending',
      'student_id': studentId,
      'device_id': deviceId,
      'created_at': toApiDateTime(DateTime.now()),
      'polls': 0,
    };
    _db.registrations[id] = registration;
    return CardRegistration.fromJson(registration);
  }

  /// Simulates a card tap after ~3 polls; every 7th student gets
  /// "card already in use".
  @override
  Future<CardRegistration> registration(int id) async {
    await _db.delay();
    final r = _db.registrations[id] ?? _db.notFound('Registration');
    if (r['status'] == 'pending') {
      r['polls'] = asInt(r['polls']) + 1;
      if (asInt(r['polls']) >= 3) {
        final studentId = r['student_id'] as int;
        final uid = _db.randomHex(8);
        if (studentId % 7 == 0) {
          r
            ..['status'] = 'rejected'
            ..['card_uid'] = uid
            ..['message'] = 'card already in use';
        } else {
          for (final c in _db.cards.where(
              (c) => c['student_id'] == studentId && c['status'] == 'active')) {
            c
              ..['status'] = 'disabled'
              ..['disabled_at'] = toApiDateTime(DateTime.now())
              ..['disabled_reason'] = 'replaced';
          }
          _db.cards.add({
            'id': _db.nextId(),
            'student_id': studentId,
            'card_uid': uid,
            'status': 'active',
            'registered_at': toApiDateTime(DateTime.now()),
            'disabled_at': null,
            'disabled_reason': null,
          });
          r
            ..['status'] = 'completed'
            ..['card_uid'] = uid
            ..['message'] = null;
        }
      }
    }
    return CardRegistration.fromJson(r);
  }
}
