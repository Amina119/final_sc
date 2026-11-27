import 'package:final_sc/features/fee_plans/data/fee_plan_models.dart';
import 'package:final_sc/features/imports/data/import_models.dart';
import 'package:final_sc/features/students/data/student_models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fixtures.dart';

void main() {
  test('StudentDetail parses the API example', () {
    final s = StudentDetail.fromJson(studentDetailJson());
    expect(s.matricule, 'ICTU20241870');
    expect(s.speciality!.label, 'SWE – Software Engineering');
    expect(s.fees!.feeStatus, FeeStatus.ok);
    expect(s.fees!.amountLeft, 100000);
    expect(s.fees!.nextDueDate, DateTime(2027, 3, 15));
    expect(s.fees!.installments.map((i) => i.isCovered), [true, true, false]);
    expect(s.activeCard!.isActive, isTrue);
  });

  test('StudentSummary tolerates unknown fee status and missing refs', () {
    final s = StudentSummary.fromJson({'id': 1, 'matricule': 'M1', 'full_name': 'X'});
    expect(s.feeStatus, FeeStatus.unknown);
    expect(s.group, isNull);
  });

  test('StudentFilters only sends set values', () {
    const f = StudentFilters(search: ' ICTU ', feeStatus: FeeStatus.notOk);
    expect(f.toQuery(), containsPair('fee_status', 'NOT_OK'));
    expect(f.toQuery()['search'], 'ICTU');
    expect(f.toQuery()['level_id'], isNull);
  });

  test('ImportPreview flags rejected rows', () {
    final p = ImportPreview.fromJson(importPreviewJson());
    expect(p.type, ImportType.payments);
    expect(p.rowsRejected, 1);
    expect(p.rows.where((r) => r.isError).single.errors, ['unknown matricule']);
  });

  test('FeePlanInput serialises installments with API dates', () {
    final input = FeePlanInput(
      academicYear: '2026-2027',
      levelId: 2,
      specialityId: 1,
      totalAmount: 200000,
      graceDays: 7,
      installments: [
        FeeInstallment(number: 1, amount: 100000, dueDate: DateTime(2026, 10, 15)),
        FeeInstallment(number: 2, amount: 100000, dueDate: DateTime(2027, 1, 5)),
      ],
    );
    final json = input.toJson();
    expect(json['level_id'], 2);
    expect((json['installments'] as List).last, {
      'number': 2,
      'amount': 100000,
      'due_date': '2027-01-05',
    });
  });
}
