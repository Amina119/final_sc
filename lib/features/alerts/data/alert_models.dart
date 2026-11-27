import '../../../core/models/refs.dart';
import '../../../core/utils/json.dart';

enum AlertType {
  doubleGateScan('double_gate_scan'),
  twoClassesSameTime('two_classes_same_time'),
  manualEntryLimit('manual_entry_limit'),
  unknown('');

  const AlertType(this.apiValue);
  final String apiValue;

  static AlertType fromApi(Object? value) => AlertType.values.firstWhere(
      (t) => t.apiValue == value && t != AlertType.unknown,
      orElse: () => AlertType.unknown);
}

class AdminAlert {
  const AdminAlert({
    required this.id,
    required this.alertType,
    this.student,
    this.cardUid,
    this.details = const {},
    this.createdAt,
    this.reviewedAt,
  });

  factory AdminAlert.fromJson(Json json) => AdminAlert(
        id: asInt(json['id']),
        alertType: AlertType.fromApi(json['alert_type']),
        student: StudentRef.maybe(json['student']),
        cardUid: asStringOrNull(json['card_uid']),
        details: asJson(json['details']),
        createdAt: asDateTime(json['created_at']),
        reviewedAt: asDateTime(json['reviewed_at']),
      );

  final int id;
  final AlertType alertType;
  final StudentRef? student;
  final String? cardUid;
  final Json details;
  final DateTime? createdAt;
  final DateTime? reviewedAt;

  bool get isOpen => reviewedAt == null;
}
