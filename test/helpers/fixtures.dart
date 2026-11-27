import 'package:final_sc/core/utils/json.dart';

/// JSON taken from the API contract examples.
Json studentDetailJson() => {
      'id': 12,
      'matricule': 'ICTU20241870',
      'full_name': 'Student Name',
      'level': {'id': 2, 'name': 'Level 2'},
      'speciality': {'id': 1, 'code': 'SWE', 'name': 'Software Engineering'},
      'group': {'id': 4, 'name': 'L2 SWE A'},
      'photo_url': null,
      'is_active': true,
      'fees': {
        'total_amount': 300000,
        'amount_paid': 200000,
        'amount_left': 100000,
        'amount_due_now': 200000,
        'fee_status': 'OK',
        'next_due_date': '2027-03-15',
        'installments': [
          {'number': 1, 'amount': 100000, 'due_date': '2026-10-15', 'is_due': true, 'is_covered': true},
          {'number': 2, 'amount': 100000, 'due_date': '2027-01-15', 'is_due': true, 'is_covered': true},
          {'number': 3, 'amount': 100000, 'due_date': '2027-03-15', 'is_due': false, 'is_covered': false},
        ],
      },
      'active_card': {
        'id': 30,
        'card_uid': '04A1B2C3',
        'status': 'active',
        'registered_at': '2026-10-02T09:14:00',
      },
      'manual_entries_this_month': 1,
      'campus_days_this_month': 18,
    };

Json importPreviewJson() => {
      'preview_id': 'b2f1c0e4',
      'type': 'payments',
      'file_name': 'payments_nov.xlsx',
      'rows_total': 3,
      'rows_ok': 2,
      'rows_rejected': 1,
      'rows': [
        {
          'row': 2,
          'status': 'ok',
          'data': {'matricule': 'ICTU20241870', 'amount': 50000, 'payment_date': '2026-11-20', 'receipt_no': 'R-6001'},
        },
        {
          'row': 3,
          'status': 'ok',
          'data': {'matricule': 'ICTU20241871', 'amount': 25000, 'payment_date': '2026-11-21', 'receipt_no': 'R-6002'},
        },
        {
          'row': 7,
          'status': 'error',
          'data': {'matricule': 'XX999', 'amount': 50000},
          'errors': ['unknown matricule'],
        },
      ],
      'expires_at': '2026-11-27T09:30:00',
    };
