import '../../../core/models/refs.dart';

abstract class ReferenceRepository {
  Future<List<LevelRef>> levels();
  Future<List<SpecialityRef>> specialities();
}
