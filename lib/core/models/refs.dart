import '../utils/json.dart';

/// Small embedded objects returned by the API (`{ "id": 2, "name": ... }`).

class LevelRef {
  const LevelRef({required this.id, required this.name});
  factory LevelRef.fromJson(Json json) =>
      LevelRef(id: asInt(json['id']), name: asString(json['name']));
  static LevelRef? maybe(Object? json) =>
      json is Map ? LevelRef.fromJson(asJson(json)) : null;

  final int id;
  final String name;

  Json toJson() => {'id': id, 'name': name};
}

class SpecialityRef {
  const SpecialityRef({required this.id, required this.code, this.name});
  factory SpecialityRef.fromJson(Json json) => SpecialityRef(
        id: asInt(json['id']),
        code: asString(json['code']),
        name: asStringOrNull(json['name']),
      );
  static SpecialityRef? maybe(Object? json) =>
      json is Map ? SpecialityRef.fromJson(asJson(json)) : null;

  final int id;
  final String code;
  final String? name;

  String get label => name == null || name!.isEmpty ? code : '$code – $name';

  Json toJson() => {'id': id, 'code': code, if (name != null) 'name': name};
}

class GroupRef {
  const GroupRef({required this.id, required this.name});
  factory GroupRef.fromJson(Json json) =>
      GroupRef(id: asInt(json['id']), name: asString(json['name']));
  static GroupRef? maybe(Object? json) =>
      json is Map ? GroupRef.fromJson(asJson(json)) : null;

  final int id;
  final String name;

  Json toJson() => {'id': id, 'name': name};
}

class CourseRef {
  const CourseRef({required this.id, required this.code, this.title});
  factory CourseRef.fromJson(Json json) => CourseRef(
        id: asInt(json['id']),
        code: asString(json['code']),
        title: asStringOrNull(json['title']),
      );
  static CourseRef? maybe(Object? json) =>
      json is Map ? CourseRef.fromJson(asJson(json)) : null;

  final int id;
  final String code;
  final String? title;

  String get label =>
      title == null || title!.isEmpty ? code : '$code – $title';
}

/// Lecturer or admin user reference: `{ "id", "full_name" }`.
class PersonRef {
  const PersonRef({required this.id, required this.fullName});
  factory PersonRef.fromJson(Json json) =>
      PersonRef(id: asInt(json['id']), fullName: asString(json['full_name']));
  static PersonRef? maybe(Object? json) =>
      json is Map ? PersonRef.fromJson(asJson(json)) : null;

  final int id;
  final String fullName;
}

class StudentRef {
  const StudentRef({
    required this.id,
    required this.matricule,
    required this.fullName,
  });
  factory StudentRef.fromJson(Json json) => StudentRef(
        id: asInt(json['id']),
        matricule: asString(json['matricule']),
        fullName: asString(json['full_name']),
      );
  static StudentRef? maybe(Object? json) =>
      json is Map ? StudentRef.fromJson(asJson(json)) : null;

  final int id;
  final String matricule;
  final String fullName;
}

class DeviceRef {
  const DeviceRef({required this.id, required this.deviceCode});
  factory DeviceRef.fromJson(Json json) => DeviceRef(
      id: asInt(json['id']), deviceCode: asString(json['device_code']));
  static DeviceRef? maybe(Object? json) =>
      json is Map ? DeviceRef.fromJson(asJson(json)) : null;

  final int id;
  final String deviceCode;
}
