import '../../students/data/student_models.dart';
import '../data/card_models.dart';

abstract class CardsRepository {
  Future<StudentCard> disable(int cardId, {required String reason});

  /// Puts the admin device in registration mode for one student.
  Future<CardRegistration> startRegistration({
    required int studentId,
    required int deviceId,
  });

  /// Polled every 2 seconds until the status is no longer `pending`.
  Future<CardRegistration> registration(int id);
}
