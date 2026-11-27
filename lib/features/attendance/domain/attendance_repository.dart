import '../../../core/network/paginated.dart';
import '../data/attendance_models.dart';

/// Read-only: sessions are written by the attendance devices.
abstract class AttendanceRepository {
  Future<Paginated<AttendanceSession>> sessions(
    SessionFilters filters, {
    int page = 1,
    int perPage = 20,
  });
  Future<AttendanceSessionDetail> session(int id);
  Future<Paginated<AttendanceSession>> lecturerAbsences({
    int? lecturerId,
    DateTime? from,
    DateTime? to,
    int page = 1,
    int perPage = 20,
  });
}
