import '../../../core/models/refs.dart';
import '../../../core/utils/json.dart';

class AttendanceSession {
  const AttendanceSession({
    required this.id,
    required this.sessionDate,
    this.group,
    this.course,
    this.lecturer,
    this.openedByRole,
    this.lecturerAbsent = false,
    this.isConfirmed = false,
    this.presentCount = 0,
    this.absentCount = 0,
    this.manualMarks = 0,
  });

  factory AttendanceSession.fromJson(Json json) => AttendanceSession(
        id: asInt(json['id']),
        sessionDate: asDateTime(json['session_date']),
        group: GroupRef.maybe(json['group']),
        course: CourseRef.maybe(json['course']),
        lecturer: PersonRef.maybe(json['lecturer']),
        openedByRole: asStringOrNull(json['opened_by_role']),
        lecturerAbsent: asBool(json['lecturer_absent']),
        isConfirmed: asBool(json['is_confirmed']),
        presentCount: asInt(json['present_count']),
        absentCount: asInt(json['absent_count']),
        manualMarks: asInt(json['manual_marks']),
      );

  final int id;
  final DateTime? sessionDate;
  final GroupRef? group;
  final CourseRef? course;
  final PersonRef? lecturer;
  final String? openedByRole;
  final bool lecturerAbsent;
  final bool isConfirmed;
  final int presentCount;
  final int absentCount;
  final int manualMarks;
}

class AttendanceRecord {
  const AttendanceRecord({
    required this.student,
    required this.status,
    this.method,
    this.markedAt,
  });

  factory AttendanceRecord.fromJson(Json json) => AttendanceRecord(
        student: StudentRef.fromJson(asJson(json['student'])),
        status: asString(json['status']),
        method: asStringOrNull(json['method']),
        markedAt: asDateTime(json['marked_at']),
      );

  final StudentRef student;
  final String status;
  final String? method;
  final DateTime? markedAt;

  bool get isPresent => status == 'present';
  bool get isManual => method == 'manual';
}

class AttendanceSessionDetail {
  const AttendanceSessionDetail({required this.session, required this.records});

  factory AttendanceSessionDetail.fromJson(Json json) => AttendanceSessionDetail(
        session: AttendanceSession.fromJson(json),
        records: asList(json['records'], AttendanceRecord.fromJson),
      );

  final AttendanceSession session;
  final List<AttendanceRecord> records;
}

class SessionFilters {
  const SessionFilters({
    this.groupId,
    this.courseId,
    this.lecturerId,
    this.from,
    this.to,
    this.lecturerAbsent,
  });

  final int? groupId;
  final int? courseId;
  final int? lecturerId;
  final DateTime? from;
  final DateTime? to;
  final bool? lecturerAbsent;

  Map<String, dynamic> toQuery() => {
        'group_id': groupId,
        'course_id': courseId,
        'lecturer_id': lecturerId,
        'from': from == null ? null : toApiDate(from!),
        'to': to == null ? null : toApiDate(to!),
        'lecturer_absent': lecturerAbsent,
      };

  @override
  bool operator ==(Object other) =>
      other is SessionFilters &&
      other.groupId == groupId &&
      other.courseId == courseId &&
      other.lecturerId == lecturerId &&
      other.from == from &&
      other.to == to &&
      other.lecturerAbsent == lecturerAbsent;

  @override
  int get hashCode => Object.hash(groupId, courseId, lecturerId, from, to, lecturerAbsent);
}
