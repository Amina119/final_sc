import '../data/fee_plan_models.dart';

abstract class FeePlansRepository {
  Future<List<FeePlan>> list({String? academicYear});

  /// The server answers 422 if installments do not add up to the total.
  Future<void> create(FeePlanInput input);
  Future<void> update(int id, FeePlanInput input);
}
