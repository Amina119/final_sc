import 'package:final_sc/core/auth/admin_user.dart';
import 'package:final_sc/core/auth/session.dart';
import 'package:final_sc/core/models/refs.dart';
import 'package:final_sc/core/network/paginated.dart';
import 'package:final_sc/core/providers.dart';
import 'package:final_sc/core/storage/token_storage.dart';
import 'package:final_sc/features/students/data/student_models.dart';
import 'package:final_sc/features/students/domain/students_repository.dart';
import 'package:final_sc/features/students/presentation/student_profile_screen.dart';
import 'package:final_sc/features/students/presentation/students_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/fixtures.dart';
import '../helpers/test_app.dart';

class MockStudentsRepository extends Mock implements StudentsRepository {}

void main() {
  late MockStudentsRepository repo;

  setUp(() {
    repo = MockStudentsRepository();
    when(() => repo.get(12)).thenAnswer((_) async => StudentDetail.fromJson(studentDetailJson()));
    when(() => repo.payments(12, page: any(named: 'page'))).thenAnswer((_) async => Paginated(
          items: [
            Payment(id: 88, amount: 100000, paymentDate: DateTime(2026, 10, 1), receiptNo: 'R-5521'),
          ],
          page: 1,
          perPage: 20,
          total: 1,
          pages: 1,
        ));
    when(() => repo.attendance(12)).thenAnswer((_) async => [
          const CourseAttendance(
            course: CourseRef(id: 5, code: 'CS4110', title: 'Compiler Construction'),
            sessionsPresent: 9,
            sessionsHeld: 12,
            attendancePct: 75,
          ),
        ]);
    when(() => repo.cards(12)).thenAnswer((_) async => []);
    when(() => repo.examEligibility(12)).thenAnswer((_) async => [
          ExamEligibility(
            examId: 3,
            course: const CourseRef(id: 5, code: 'CS4110'),
            examDate: DateTime(2027, 1, 20),
            isEligible: false,
            feesOk: true,
            attendancePct: 68,
            attendanceOk: false,
            reason: 'attendance 68%',
          ),
        ]);
  });

  Future<void> pumpProfile(WidgetTester tester, AdminRole role) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final session = Session(InMemoryTokenStorage());
    await session.start(
      token: 't',
      expiresAt: DateTime.now().add(const Duration(hours: 8)),
      user: AdminUser(id: 1, fullName: 'Admin', email: 'a@school.cm', role: role),
      persist: false,
    );
    await pumpScreen(
      tester,
      const StudentProfileScreen(studentId: 12),
      overrides: [
        studentsRepositoryProvider.overrideWithValue(repo),
        sessionProvider.overrideWith((ref) => session),
      ],
    );
  }

  testWidgets('shows identity, fees in FCFA and installments', (tester) async {
    await pumpProfile(tester, AdminRole.finance);

    expect(find.text('Student Name'), findsWidgets);
    expect(find.byKey(const Key('profile_matricule')), findsOneWidget);
    expect(find.text('ICTU20241870'), findsOneWidget);
    expect(find.text('300 000 FCFA'), findsOneWidget);
    expect(find.text('200 000 FCFA'), findsWidgets);
    expect(find.text('15/03/2027'), findsOneWidget);
    expect(find.text('Paid'), findsNWidgets(2));
    expect(find.text('Unpaid'), findsOneWidget);

    expect(find.text('Payments history'), findsOneWidget);
    expect(find.textContaining('R-5521'), findsOneWidget);
  });

  testWidgets('hides payments for roles without access', (tester) async {
    await pumpProfile(tester, AdminRole.academic);
    expect(find.text('Payments history'), findsNothing);
    verifyNever(() => repo.payments(any(), page: any(named: 'page')));
  });

  testWidgets('exam tab shows eligibility and the reason', (tester) async {
    await pumpProfile(tester, AdminRole.superAdmin);
    await tester.tap(find.text('Exams'));
    await tester.pumpAndSettle();
    expect(find.text('Not eligible'), findsOneWidget);
    expect(find.text('Reason: attendance 68%'), findsOneWidget);
  });
}
