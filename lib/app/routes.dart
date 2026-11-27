import '../core/auth/permissions.dart';

/// Route paths and the permission(s) needed to open them.
abstract final class Routes {
  static const login = '/login';
  static const dashboard = '/';
  static const students = '/students';
  static const newStudent = '/students/new';
  static String student(int id) => '/students/$id';
  static String editStudent(int id) => '/students/$id/edit';
  static const imports = '/imports';
  static const importPreview = '/imports/preview';
  static const feePlans = '/fee-plans';
  static const newFeePlan = '/fee-plans/new';
  static String feePlan(int id) => '/fee-plans/$id';
  static String editFeePlan(int id) => '/fee-plans/$id/edit';
  static const cards = '/cards';
  static const cardRegistration = '/cards/register';
  static const academics = '/academics';
  static String group(int id) => '/academics/groups/$id';
  static const attendance = '/attendance';
  static String attendanceSession(int id) => '/attendance/sessions/$id';
  static const devices = '/devices';
  static const exams = '/exams';
  static String exam(int id) => '/exams/$id';
  static const alerts = '/alerts';
  static const reports = '/reports';
  static const settings = '/settings';

  static const reportPermissions = [
    Permission.reportFees,
    Permission.reportAttendance,
    Permission.reportExams,
  ];

  /// Most specific prefixes first.
  static const guards = <String, List<Permission>>{
    '/students/new': [Permission.editStudents],
    '/students/': [Permission.viewStudents],
    '/students': [Permission.viewStudents],
    '/imports': [Permission.viewImports],
    '/fee-plans': [Permission.manageFeePlans],
    '/cards': [Permission.manageCards],
    '/academics': [Permission.viewAcademics],
    '/attendance': [Permission.viewAttendance],
    '/devices': [Permission.viewDevices],
    '/exams': [Permission.viewExams],
    '/alerts': [Permission.viewAlerts],
    '/reports': reportPermissions,
  };

  static List<Permission>? requiredFor(String location) {
    if (RegExp(r'^/students/\d+/edit$').hasMatch(location)) {
      return const [Permission.editStudents];
    }
    for (final e in guards.entries) {
      if (location == e.key || location.startsWith(e.key)) return e.value;
    }
    return null;
  }
}
