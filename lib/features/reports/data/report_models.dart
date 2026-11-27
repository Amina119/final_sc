import '../../../core/auth/permissions.dart';
import '../../../core/utils/json.dart';

enum ReportType {
  lowAttendance('low-attendance', Permission.reportAttendance),
  overdueFees('overdue-fees', Permission.reportFees),
  examList('exam-list', Permission.reportExams);

  const ReportType(this.apiValue, this.permission);
  final String apiValue;
  final Permission permission;
}

enum ReportFormat { xlsx, pdf }

class ReportQuery {
  const ReportQuery({
    required this.type,
    this.format = ReportFormat.xlsx,
    this.levelId,
    this.groupId,
    this.courseId,
    this.examId,
    this.from,
    this.to,
    this.threshold,
  });

  final ReportType type;
  final ReportFormat format;
  final int? levelId;
  final int? groupId;
  final int? courseId;
  final int? examId;
  final DateTime? from;
  final DateTime? to;

  /// Low-attendance threshold in % (server default 75).
  final int? threshold;

  Map<String, dynamic> toQuery() => {
        'format': format.name,
        'level_id': levelId,
        'group_id': groupId,
        'course_id': courseId,
        'exam_id': examId,
        'from': from == null ? null : toApiDate(from!),
        'to': to == null ? null : toApiDate(to!),
        if (type == ReportType.lowAttendance) 'threshold': threshold,
      };

  String get fallbackFileName =>
      '${type.apiValue}_${toApiDate(DateTime.now())}.${format.name}';
}
