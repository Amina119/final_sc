import '../../../core/mock/mock_db.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/json.dart';
import '../domain/fee_plans_repository.dart';
import 'fee_plan_models.dart';

class FeePlansApiRepository implements FeePlansRepository {
  FeePlansApiRepository(this._api);
  final ApiClient _api;

  @override
  Future<List<FeePlan>> list({String? academicYear}) async => asList(
      await _api.get('/fee-plans', query: {'academic_year': academicYear}),
      FeePlan.fromJson);

  @override
  Future<void> create(FeePlanInput input) =>
      _api.post('/fee-plans', body: input.toJson());

  @override
  Future<void> update(int id, FeePlanInput input) =>
      _api.put('/fee-plans/$id', body: input.toJson());
}

class FeePlansMockRepository implements FeePlansRepository {
  FeePlansMockRepository(this._db);
  final MockDb _db;

  @override
  Future<List<FeePlan>> list({String? academicYear}) async {
    await _db.delay();
    return asList(
        _db.feePlans.where((p) => academicYear == null || p['academic_year'] == academicYear).toList(),
        FeePlan.fromJson);
  }

  Json _json(FeePlanInput input, int id) {
    final sum = input.installments.fold<int>(0, (s, i) => s + i.amount);
    if (sum != input.totalAmount) {
      _db.businessRule('Installments do not add up to total_amount');
    }
    return {
      'id': id,
      'academic_year': input.academicYear,
      'level': _db.levelRef(input.levelId),
      'speciality': _db.specialityRef(input.specialityId),
      'total_amount': input.totalAmount,
      'grace_days': input.graceDays,
      'installments': [for (final i in input.installments) i.toJson()],
    };
  }

  @override
  Future<void> create(FeePlanInput input) async {
    await _db.delay();
    _db.feePlans.add(_json(input, _db.nextId()));
  }

  @override
  Future<void> update(int id, FeePlanInput input) async {
    await _db.delay();
    _db.byId(_db.feePlans, id, 'Fee plan').addAll(_json(input, id));
  }
}
