import '../../../core/utils/json.dart';

enum RegistrationStatus { pending, completed, rejected, expired }

class CardRegistration {
  const CardRegistration({
    required this.id,
    required this.status,
    this.studentId,
    this.deviceId,
    this.cardUid,
    this.message,
    this.createdAt,
  });

  factory CardRegistration.fromJson(Json json) => CardRegistration(
        id: asInt(json['id']),
        status: RegistrationStatus.values.firstWhere(
          (s) => s.name == json['status'],
          orElse: () => RegistrationStatus.pending,
        ),
        studentId: asIntOrNull(json['student_id']),
        deviceId: asIntOrNull(json['device_id']),
        cardUid: asStringOrNull(json['card_uid']),
        message: asStringOrNull(json['message']),
        createdAt: asDateTime(json['created_at']),
      );

  final int id;
  final RegistrationStatus status;
  final int? studentId;
  final int? deviceId;
  final String? cardUid;
  final String? message;
  final DateTime? createdAt;

  bool get isFinished => status != RegistrationStatus.pending;
}
