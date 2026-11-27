import '../../../core/models/refs.dart';
import '../../../core/utils/json.dart';

class Course {
  const Course({
    required this.id,
    required this.code,
    required this.title,
    this.level,
    this.speciality,
    this.semester,
    this.isArchived = false,
  });

  factory Course.fromJson(Json json) => Course(
        id: asInt(json['id']),
        code: asString(json['code']),
        title: asString(json['title']),
        level: LevelRef.maybe(json['level']) ??
            (json['level_id'] == null
                ? null
                : LevelRef(id: asInt(json['level_id']), name: '')),
        speciality: SpecialityRef.maybe(json['speciality']) ??
            (json['speciality_id'] == null
                ? null
                : SpecialityRef(id: asInt(json['speciality_id']), code: '')),
        semester: asIntOrNull(json['semester']),
        isArchived: asBool(json['is_archived']),
      );

  final int id;
  final String code;
  final String title;
  final LevelRef? level;
  final SpecialityRef? speciality;
  final int? semester;
  final bool isArchived;

  String get label => '$code – $title';
}

class CourseInput {
  const CourseInput({
    required this.code,
    required this.title,
    required this.levelId,
    required this.specialityId,
    required this.semester,
  });

  final String code;
  final String title;
  final int levelId;
  final int specialityId;
  final int semester;

  Json toJson() => {
        'code': code,
        'title': title,
        'level_id': levelId,
        'speciality_id': specialityId,
        'semester': semester,
      };
}

class Lecturer {
  const Lecturer({
    required this.id,
    required this.fullName,
    this.email,
    this.phone,
    this.cardUid,
    this.isArchived = false,
  });

  factory Lecturer.fromJson(Json json) => Lecturer(
        id: asInt(json['id']),
        fullName: asString(json['full_name']),
        email: asStringOrNull(json['email']),
        phone: asStringOrNull(json['phone']),
        cardUid: asStringOrNull(json['card_uid']),
        isArchived: asBool(json['is_archived']),
      );

  final int id;
  final String fullName;
  final String? email;
  final String? phone;
  final String? cardUid;
  final bool isArchived;
}

class LecturerInput {
  const LecturerInput({
    required this.fullName,
    this.email,
    this.phone,
    this.cardUid,
  });

  final String fullName;
  final String? email;
  final String? phone;
  final String? cardUid;

  Json toJson() => {
        'full_name': fullName,
        'email': email,
        'phone': phone,
        'card_uid': cardUid,
      };
}

class GroupSummary {
  const GroupSummary({
    required this.id,
    required this.name,
    required this.academicYear,
    this.level,
    this.speciality,
    this.studentsCount,
  });

  factory GroupSummary.fromJson(Json json) => GroupSummary(
        id: asInt(json['id']),
        name: asString(json['name']),
        academicYear: asString(json['academic_year']),
        level: LevelRef.maybe(json['level']),
        speciality: SpecialityRef.maybe(json['speciality']),
        studentsCount: asIntOrNull(json['students_count']),
      );

  final int id;
  final String name;
  final String academicYear;
  final LevelRef? level;
  final SpecialityRef? speciality;
  final int? studentsCount;
}

class GroupCourseAssignment {
  const GroupCourseAssignment({required this.course, this.lecturer});

  factory GroupCourseAssignment.fromJson(Json json) => GroupCourseAssignment(
        course: CourseRef.fromJson(asJson(json['course'])),
        lecturer: PersonRef.maybe(json['lecturer']),
      );

  final CourseRef course;
  final PersonRef? lecturer;
}

class GroupDetail {
  const GroupDetail({
    required this.id,
    required this.name,
    required this.academicYear,
    this.level,
    this.speciality,
    this.delegate,
    this.assistant,
    this.courses = const [],
    this.studentsCount = 0,
    this.device,
  });

  factory GroupDetail.fromJson(Json json) => GroupDetail(
        id: asInt(json['id']),
        name: asString(json['name']),
        academicYear: asString(json['academic_year']),
        level: LevelRef.maybe(json['level']),
        speciality: SpecialityRef.maybe(json['speciality']),
        delegate: StudentRef.maybe(json['delegate']),
        assistant: StudentRef.maybe(json['assistant']),
        courses: asList(json['courses'], GroupCourseAssignment.fromJson),
        studentsCount: asInt(json['students_count']),
        device: DeviceRef.maybe(json['device']),
      );

  final int id;
  final String name;
  final String academicYear;
  final LevelRef? level;
  final SpecialityRef? speciality;
  final StudentRef? delegate;
  final StudentRef? assistant;
  final List<GroupCourseAssignment> courses;
  final int studentsCount;
  final DeviceRef? device;
}

class GroupInput {
  const GroupInput({
    required this.name,
    required this.academicYear,
    required this.levelId,
    required this.specialityId,
  });

  final String name;
  final String academicYear;
  final int levelId;
  final int specialityId;

  Json toJson() => {
        'name': name,
        'academic_year': academicYear,
        'level_id': levelId,
        'speciality_id': specialityId,
      };
}

typedef CourseAssignmentInput = ({int courseId, int lecturerId});
