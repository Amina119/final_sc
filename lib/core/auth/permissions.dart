import 'admin_user.dart';

/// UI-level permissions used to hide screens and actions.
/// The server remains the authority (it answers 403 otherwise).
enum Permission {
  viewStudents,
  editStudents,
  viewPayments,
  importStudents,
  importPayments,
  viewImports,
  manageFeePlans,
  manageCards,
  viewAcademics,
  editAcademics,
  viewAttendance,
  viewDevices,
  manageDevices,
  switchDeviceMode,
  syncDevices,
  viewExams,
  createExams,
  overrideExams,
  syncExams,
  viewAlerts,
  reportFees,
  reportAttendance,
  reportExams,
}

const _finance = {
  Permission.viewStudents,
  Permission.viewPayments,
  Permission.importPayments,
  Permission.viewImports,
  Permission.manageFeePlans,
  Permission.viewExams,
  Permission.overrideExams,
  Permission.syncExams,
  Permission.viewAlerts,
  Permission.reportFees,
};

const _academic = {
  Permission.viewStudents,
  Permission.viewAcademics,
  Permission.editAcademics,
  Permission.viewAttendance,
  Permission.viewDevices,
  Permission.switchDeviceMode,
  Permission.syncDevices,
  Permission.viewExams,
  Permission.createExams,
  Permission.syncExams,
  Permission.viewAlerts,
  Permission.reportAttendance,
  Permission.reportExams,
};

extension RolePermissions on AdminRole {
  bool can(Permission permission) => switch (this) {
        AdminRole.superAdmin => true,
        AdminRole.finance => _finance.contains(permission),
        AdminRole.academic => _academic.contains(permission),
      };

  bool canAny(Iterable<Permission> permissions) => permissions.any(can);
}
