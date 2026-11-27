import '../../../core/models/refs.dart';
import '../../../core/utils/json.dart';

class Exam {
  const Exam({
    required this.id,
    required this.course,
    required this.examDate,
    required this.hall,
    this.device,
    this.scannedCount = 0,
    this.eligibleCount = 0,
  });

  factory Exam.fromJson(Json json) => Exam(
        id: asInt(json['id']),
        course: CourseRef.fromJson(asJson(json['course'])),
        examDate: asDateTime(json['exam_date']),
        hall: asString(json['hall']),
        device: DeviceRef.maybe(json['device']),
        scannedCount: asInt(json['scanned_count']),
        eligibleCount: asInt(json['eligible_count']),
      );

  final int id;
  final CourseRef course;
  final DateTime? examDate;
  final String hall;
  final DeviceRef? device;
  final int scannedCount;
  final int eligibleCount;
}

class ExamInput {
  const ExamInput({
    required this.courseId,
    required this.examDate,
    required this.hall,
    required this.deviceId,
  });

  final int courseId;
  final DateTime examDate;
  final String hall;
  final int? deviceId;

  Json toJson() => {
        'course_id': courseId,
        'exam_date': toApiDate(examDate),
        'hall': hall,
        'device_id': deviceId,
      };
}

class ExamScan {
  const ExamScan({
    required this.student,
    this.scannedAt,
    required this.isEligible,
    this.reason,
    this.overrideApplied = false,
  });

  factory ExamScan.fromJson(Json json) => ExamScan(
        student: StudentRef.fromJson(asJson(json['student'])),
        scannedAt: asDateTime(json['scanned_at']),
        isEligible: asBool(json['is_eligible']),
        reason: asStringOrNull(json['reason']),
        overrideApplied: asBool(json['override_applied']),
      );

  final StudentRef student;
  final DateTime? scannedAt;
  final bool isEligible;
  final String? reason;
  final bool overrideApplied;
}

class ExamOverride {
  const ExamOverride({
    required this.id,
    required this.examId,
    required this.studentId,
    this.approvedBy,
    this.createdAt,
  });

  factory ExamOverride.fromJson(Json json) => ExamOverride(
        id: asInt(json['id']),
        examId: asInt(json['exam_id']),
        studentId: asInt(json['student_id']),
        approvedBy: PersonRef.maybe(json['approved_by']),
        createdAt: asDateTime(json['created_at']),
      );

  final int id;
  final int examId;
  final int studentId;
  final PersonRef? approvedBy;
  final DateTime? createdAt;
}
