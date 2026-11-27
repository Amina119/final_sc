import '../../../core/mock/mock_db.dart';
import '../../../core/models/refs.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/json.dart';
import '../domain/reference_repository.dart';

class ReferenceApiRepository implements ReferenceRepository {
  ReferenceApiRepository(this._api);
  final ApiClient _api;

  @override
  Future<List<LevelRef>> levels() async =>
      asList(await _api.get('/levels'), LevelRef.fromJson);

  @override
  Future<List<SpecialityRef>> specialities() async =>
      asList(await _api.get('/specialities'), SpecialityRef.fromJson);
}

class ReferenceMockRepository implements ReferenceRepository {
  ReferenceMockRepository(this._db);
  final MockDb _db;

  @override
  Future<List<LevelRef>> levels() async {
    await _db.delay();
    return asList(_db.levels, LevelRef.fromJson);
  }

  @override
  Future<List<SpecialityRef>> specialities() async {
    await _db.delay();
    return asList(_db.specialities, SpecialityRef.fromJson);
  }
}
