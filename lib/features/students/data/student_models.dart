import '../../../core/models/refs.dart';
import '../../../core/utils/json.dart';

enum FeeStatus {
  ok('OK'),
  notOk('NOT_OK'),
  unknown('');

  const FeeStatus(this.apiValue);
  final String apiValue;

  static FeeStatus fromApi(Object? value) => FeeStatus.values.firstWhere(
      (s) => s.apiValue == value && s != FeeStatus.unknown,
      orElse: () => FeeStatus.unknown);

  bool? get isOk => this == FeeStatus.unknown ? null : this == FeeStatus.ok;
}

class StudentSummary {
  const StudentSummary({
    required this.id,
    required this.matricule,
    required this.fullName,
    this.level,
    this.speciality,
    this.group,
    this.photoUrl,
    this.feeStatus = FeeStatus.unknown,
  });

  factory StudentSummary.fromJson(Json json) => StudentSummary(
        id: asInt(json['id']),
        matricule: asString(json['matricule']),
        fullName: asString(json['full_name']),
        level: LevelRef.maybe(json['level']),
        speciality: SpecialityRef.maybe(json['speciality']),
        group: GroupRef.maybe(json['group']),
        photoUrl: asStringOrNull(json['photo_url']),
        feeStatus: FeeStatus.fromApi(json['fee_status']),
      );

  final int id;
  final String matricule;
  final String fullName;
  final LevelRef? level;
  final SpecialityRef? speciality;
  final GroupRef? group;
  final String? photoUrl;
  final FeeStatus feeStatus;
}

class StudentInstallment {
  const StudentInstallment({
    required this.number,
    required this.amount,
    required this.dueDate,
    required this.isDue,
    required this.isCovered,
  });

  factory StudentInstallment.fromJson(Json json) => StudentInstallment(
        number: asInt(json['number']),
        amount: asInt(json['amount']),
        dueDate: asDateTime(json['due_date']),
        isDue: asBool(json['is_due']),
        isCovered: asBool(json['is_covered']),
      );

  final int number;
  final int amount;
  final DateTime? dueDate;
  final bool isDue;
  final bool isCovered;
}

class StudentFees {
  const StudentFees({
    required this.totalAmount,
    required this.amountPaid,
    required this.amountLeft,
    required this.amountDueNow,
    required this.feeStatus,
    required this.nextDueDate,
    required this.installments,
  });

  factory StudentFees.fromJson(Json json) => StudentFees(
        totalAmount: asInt(json['total_amount']),
        amountPaid: asInt(json['amount_paid']),
        amountLeft: asInt(json['amount_left']),
        amountDueNow: asInt(json['amount_due_now']),
        feeStatus: FeeStatus.fromApi(json['fee_status']),
        nextDueDate: asDateTime(json['next_due_date']),
        installments: asList(json['installments'], StudentInstallment.fromJson),
      );

  final int totalAmount;
  final int amountPaid;
  final int amountLeft;
  final int amountDueNow;
  final FeeStatus feeStatus;
  final DateTime? nextDueDate;
  final List<StudentInstallment> installments;
}

class StudentCard {
  const StudentCard({
    required this.id,
    required this.cardUid,
    required this.status,
    this.registeredAt,
    this.disabledAt,
    this.disabledReason,
  });

  factory StudentCard.fromJson(Json json) => StudentCard(
        id: asInt(json['id']),
        cardUid: asString(json['card_uid']),
        status: asString(json['status']),
        registeredAt: asDateTime(json['registered_at']),
        disabledAt: asDateTime(json['disabled_at']),
        disabledReason: asStringOrNull(json['disabled_reason']),
      );

  static StudentCard? maybe(Object? json) =>
      json is Map ? StudentCard.fromJson(asJson(json)) : null;

  final int id;
  final String cardUid;
  final String status;
  final DateTime? registeredAt;
  final DateTime? disabledAt;
  final String? disabledReason;

  bool get isActive => status == 'active';
}

class StudentDetail {
  const StudentDetail({
    required this.id,
    required this.matricule,
    required this.fullName,
    this.level,
    this.speciality,
    this.group,
    this.photoUrl,
    this.isActive = true,
    this.fees,
    this.activeCard,
    this.manualEntriesThisMonth = 0,
    this.campusDaysThisMonth = 0,
  });

  factory StudentDetail.fromJson(Json json) => StudentDetail(
        id: asInt(json['id']),
        matricule: asString(json['matricule']),
        fullName: asString(json['full_name']),
        level: LevelRef.maybe(json['level']),
        speciality: SpecialityRef.maybe(json['speciality']),
        group: GroupRef.maybe(json['group']),
        photoUrl: asStringOrNull(json['photo_url']),
        isActive: asBool(json['is_active'], true),
        fees: json['fees'] is Map ? StudentFees.fromJson(asJson(json['fees'])) : null,
        activeCard: StudentCard.maybe(json['active_card']),
        manualEntriesThisMonth: asInt(json['manual_entries_this_month']),
        campusDaysThisMonth: asInt(json['campus_days_this_month']),
      );

  final int id;
  final String matricule;
  final String fullName;
  final LevelRef? level;
  final SpecialityRef? speciality;
  final GroupRef? group;
  final String? photoUrl;
  final bool isActive;
  final StudentFees? fees;
  final StudentCard? activeCard;
  final int manualEntriesThisMonth;
  final int campusDaysThisMonth;
}

class Payment {
  const Payment({
    required this.id,
    required this.amount,
    required this.paymentDate,
    required this.receiptNo,
    this.importId,
  });

  factory Payment.fromJson(Json json) => Payment(
        id: asInt(json['id']),
        amount: asInt(json['amount']),
        paymentDate: asDateTime(json['payment_date']),
        receiptNo: asString(json['receipt_no']),
        importId: asIntOrNull(json['import_id']),
      );

  final int id;
  final int amount;
  final DateTime? paymentDate;
  final String receiptNo;
  final int? importId;
}

class CourseAttendance {
  const CourseAttendance({
    required this.course,
    required this.sessionsPresent,
    required this.sessionsHeld,
    required this.attendancePct,
  });

  factory CourseAttendance.fromJson(Json json) => CourseAttendance(
        course: CourseRef.fromJson(asJson(json['course'])),
        sessionsPresent: asInt(json['sessions_present']),
        sessionsHeld: asInt(json['sessions_held']),
        attendancePct: asDouble(json['attendance_pct']),
      );

  final CourseRef course;
  final int sessionsPresent;
  final int sessionsHeld;
  final double attendancePct;
}

class CampusDays {
  const CampusDays({required this.month, required this.days, required this.count});

  factory CampusDays.fromJson(Json json) => CampusDays(
        month: asString(json['month']),
        days: asStringList(json['days'])
            .map(DateTime.tryParse)
            .whereType<DateTime>()
            .toList(),
        count: asInt(json['count']),
      );

  final String month;
  final List<DateTime> days;
  final int count;
}

class ExamEligibility {
  const ExamEligibility({
    required this.examId,
    required this.course,
    required this.examDate,
    required this.isEligible,
    required this.feesOk,
    required this.attendancePct,
    required this.attendanceOk,
    this.reason,
    this.override,
  });

  factory ExamEligibility.fromJson(Json json) => ExamEligibility(
        examId: asInt(json['exam_id']),
        course: CourseRef.fromJson(asJson(json['course'])),
        examDate: asDateTime(json['exam_date']),
        isEligible: asBool(json['is_eligible']),
        feesOk: asBool(json['fees_ok']),
        attendancePct: asDouble(json['attendance_pct']),
        attendanceOk: asBool(json['attendance_ok']),
        reason: asStringOrNull(json['reason']),
        override: asJsonOrNull(json['override']),
      );

  final int examId;
  final CourseRef course;
  final DateTime? examDate;
  final bool isEligible;
  final bool feesOk;
  final double attendancePct;
  final bool attendanceOk;
  final String? reason;
  final Json? override;
}

/// Body of `POST/PUT /students` (same columns as the Excel template).
class StudentInput {
  const StudentInput({
    required this.matricule,
    required this.fullName,
    required this.levelId,
    required this.specialityId,
    required this.groupId,
  });

  final String matricule;
  final String fullName;
  final int levelId;
  final int specialityId;
  final int? groupId;

  Json toJson() => {
        'matricule': matricule,
        'full_name': fullName,
        'level_id': levelId,
        'speciality_id': specialityId,
        'group_id': groupId,
      };
}

class StudentFilters {
  const StudentFilters({
    this.search = '',
    this.levelId,
    this.specialityId,
    this.groupId,
    this.feeStatus,
  });

  final String search;
  final int? levelId;
  final int? specialityId;
  final int? groupId;
  final FeeStatus? feeStatus;

  bool get isDefault =>
      search.isEmpty &&
      levelId == null &&
      specialityId == null &&
      groupId == null &&
      feeStatus == null;

  int get activeCount => [levelId, specialityId, groupId, feeStatus]
      .where((e) => e != null)
      .length;

  Map<String, dynamic> toQuery() => {
        'search': search.trim(),
        'level_id': levelId,
        'speciality_id': specialityId,
        'group_id': groupId,
        'fee_status': feeStatus?.apiValue,
      };

  StudentFilters withSearch(String value) => StudentFilters(
        search: value,
        levelId: levelId,
        specialityId: specialityId,
        groupId: groupId,
        feeStatus: feeStatus,
      );

  @override
  bool operator ==(Object other) =>
      other is StudentFilters &&
      other.search == search &&
      other.levelId == levelId &&
      other.specialityId == specialityId &&
      other.groupId == groupId &&
      other.feeStatus == feeStatus;

  @override
  int get hashCode =>
      Object.hash(search, levelId, specialityId, groupId, feeStatus);
}
