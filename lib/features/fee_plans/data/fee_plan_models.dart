import '../../../core/models/refs.dart';
import '../../../core/utils/json.dart';

class FeeInstallment {
  const FeeInstallment({
    required this.number,
    required this.amount,
    required this.dueDate,
  });

  factory FeeInstallment.fromJson(Json json) => FeeInstallment(
        number: asInt(json['number']),
        amount: asInt(json['amount']),
        dueDate: asDateTime(json['due_date']) ?? DateTime(1970),
      );

  final int number;
  final int amount;
  final DateTime dueDate;

  Json toJson() => {
        'number': number,
        'amount': amount,
        'due_date': toApiDate(dueDate),
      };
}

class FeePlan {
  const FeePlan({
    required this.id,
    required this.academicYear,
    required this.level,
    required this.speciality,
    required this.totalAmount,
    required this.graceDays,
    required this.installments,
  });

  factory FeePlan.fromJson(Json json) => FeePlan(
        id: asInt(json['id']),
        academicYear: asString(json['academic_year']),
        level: LevelRef.maybe(json['level']),
        speciality: SpecialityRef.maybe(json['speciality']),
        totalAmount: asInt(json['total_amount']),
        graceDays: asInt(json['grace_days']),
        installments: asList(json['installments'], FeeInstallment.fromJson),
      );

  final int id;
  final String academicYear;
  final LevelRef? level;
  final SpecialityRef? speciality;
  final int totalAmount;
  final int graceDays;
  final List<FeeInstallment> installments;

  String get title => [level?.name, speciality?.code].whereType<String>().join(' · ');
}

class FeePlanInput {
  const FeePlanInput({
    required this.academicYear,
    required this.levelId,
    required this.specialityId,
    required this.totalAmount,
    required this.graceDays,
    required this.installments,
  });

  final String academicYear;
  final int levelId;
  final int specialityId;
  final int totalAmount;
  final int graceDays;
  final List<FeeInstallment> installments;

  Json toJson() => {
        'academic_year': academicYear,
        'level_id': levelId,
        'speciality_id': specialityId,
        'total_amount': totalAmount,
        'grace_days': graceDays,
        'installments': [for (final i in installments) i.toJson()],
      };
}
