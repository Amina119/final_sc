import '../../../core/network/paginated.dart';
import '../data/exam_models.dart';

abstract class ExamsRepository {
  Future<Paginated<Exam>> list({
    int? courseId,
    DateTime? from,
    DateTime? to,
    int page = 1,
    int perPage = 20,
  });
  Future<void> create(ExamInput input);
  Future<Paginated<ExamScan>> scans(int examId, {int page = 1, int perPage = 50});

  /// Reason is mandatory; the server logs who approved it.
  Future<ExamOverride> overrideResult(int examId, {required int studentId, required String reason});

  /// Asks the exam's device to sync now (e.g. after an override).
  Future<void> sync(int examId);
}
