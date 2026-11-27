import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import '../network/api_client.dart';
import '../network/api_exception.dart';
import '../utils/json.dart';

/// In-memory fake backend returning API-shaped JSON (see the API contract).
/// Used when `USE_MOCK=true` so the app runs before the Flask API is ready.
/// It roughly imitates the server rules only to produce believable data;
/// the real rules live on the server.
class MockDb {
  MockDb({this.latency = const Duration(milliseconds: 350), DateTime? today})
      : today = _dateOnly(today ?? DateTime.now()) {
    _seed();
  }

  final Duration latency;
  final DateTime today;
  int _nextId = 1000;
  final _random = Random(7);

  int nextId() => _nextId++;

  /// Logged-in mock user (set by the mock login), used for "approved by".
  int currentUserId = 1;

  Json get currentUserRef {
    final u = byId(users, currentUserId, 'User');
    return {'id': u['id'], 'full_name': u['full_name']};
  }

  Future<void> delay() => latency == Duration.zero
      ? Future<void>.value()
      : Future<void>.delayed(latency);

  // ---- Tables -------------------------------------------------------------
  final users = <Json>[];
  final levels = <Json>[];
  final specialities = <Json>[];
  final lecturers = <Json>[];
  final courses = <Json>[];
  final groups = <Json>[];
  final students = <Json>[];
  final cards = <Json>[];
  final payments = <Json>[];
  final feePlans = <Json>[];
  final devices = <Json>[];
  final sessions = <Json>[];
  final exams = <Json>[];
  final examScans = <Json>[];
  final overrides = <Json>[];
  final alerts = <Json>[];
  final imports = <Json>[];
  final previews = <String, Json>{};
  final registrations = <int, Json>{};

  // ---- Generic helpers ----------------------------------------------------
  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static int hash(int a, int b) =>
      ((a * 73856093) ^ (b * 19349663)) & 0x7fffffff;

  Json pageOf(List<Json> all, int page, int perPage) {
    final total = all.length;
    final pages = max(1, (total / perPage).ceil());
    final start = (page - 1) * perPage;
    final items = start >= total
        ? <Json>[]
        : all.sublist(start, min(total, start + perPage));
    return {
      'items': items,
      'page': page,
      'per_page': perPage,
      'total': total,
      'pages': pages,
    };
  }

  Never notFound(String what) => throw ApiException(
        kind: ApiErrorKind.notFound,
        statusCode: 404,
        code: 'NOT_FOUND',
        message: '$what not found',
      );

  Never conflict(String message, [Map<String, String> fields = const {}]) =>
      throw ApiException(
        kind: ApiErrorKind.conflict,
        statusCode: 409,
        code: 'CONFLICT',
        message: message,
        fields: fields,
      );

  Never businessRule(String message) => throw ApiException(
        kind: ApiErrorKind.businessRule,
        statusCode: 422,
        code: 'BUSINESS_RULE',
        message: message,
      );

  Json byId(List<Json> table, int id, String what) =>
      table.firstWhere((e) => e['id'] == id, orElse: () => notFound(what));

  DownloadedFile fakeFile(String fileName) => DownloadedFile(
        fileName: fileName,
        bytes: Uint8List.fromList(utf8.encode(
            'Mock file. Connect the real API (USE_MOCK=false) to get the '
            'generated document.')),
      );

  // ---- References ---------------------------------------------------------
  Json levelRef(int id) => {'id': id, 'name': byId(levels, id, 'Level')['name']};

  Json specialityRef(int id, {bool withName = false}) {
    final s = byId(specialities, id, 'Speciality');
    return {
      'id': id,
      'code': s['code'],
      if (withName) 'name': s['name'],
    };
  }

  Json groupRef(int id) => {'id': id, 'name': byId(groups, id, 'Group')['name']};

  Json courseRef(int id, {bool withTitle = false}) {
    final c = byId(courses, id, 'Course');
    return {
      'id': id,
      'code': c['code'],
      if (withTitle) 'title': c['title'],
    };
  }

  Json lecturerRef(int id) =>
      {'id': id, 'full_name': byId(lecturers, id, 'Lecturer')['full_name']};

  Json studentRef(int id) {
    final s = byId(students, id, 'Student');
    return {'id': id, 'matricule': s['matricule'], 'full_name': s['full_name']};
  }

  Json deviceRef(int id) =>
      {'id': id, 'device_code': byId(devices, id, 'Device')['device_code']};

  int get academicStartYear => today.month >= 9 ? today.year : today.year - 1;
  String get academicYear => '$academicStartYear-${academicStartYear + 1}';

  // ---- Students -----------------------------------------------------------
  Json feePlanFor(Json student) => feePlans.firstWhere(
        (p) =>
            p['level']['id'] == student['level_id'] &&
            p['speciality']['id'] == student['speciality_id'] &&
            p['academic_year'] == academicYear,
        orElse: () => feePlans.first,
      );

  Json feesFor(Json student) {
    final plan = feePlanFor(student);
    final paid = asInt(student['amount_paid']);
    final grace = Duration(days: asInt(plan['grace_days']));
    var cumulative = 0;
    var dueNow = 0;
    var dueWithGrace = 0;
    String? nextDue;
    final installments = <Json>[];
    for (final i in asList(plan['installments'], (j) => j)) {
      final due = DateTime.parse(i['due_date'] as String);
      final amount = asInt(i['amount']);
      cumulative += amount;
      final isDue = !due.isAfter(today);
      if (isDue) dueNow += amount;
      if (!due.add(grace).isAfter(today)) dueWithGrace += amount;
      final covered = paid >= cumulative;
      if (!covered && nextDue == null) nextDue = i['due_date'] as String;
      installments.add({
        'number': i['number'],
        'amount': amount,
        'due_date': i['due_date'],
        'is_due': isDue,
        'is_covered': covered,
      });
    }
    final total = asInt(plan['total_amount']);
    return {
      'total_amount': total,
      'amount_paid': paid,
      'amount_left': max(0, total - paid),
      'amount_due_now': dueNow,
      'fee_status': paid >= dueWithGrace ? 'OK' : 'NOT_OK',
      'next_due_date': nextDue,
      'installments': installments,
    };
  }

  String feeStatusOf(Json student) => feesFor(student)['fee_status'] as String;

  Json studentSummaryJson(Json s) => {
        'id': s['id'],
        'matricule': s['matricule'],
        'full_name': s['full_name'],
        'level': levelRef(s['level_id'] as int),
        'speciality': specialityRef(s['speciality_id'] as int),
        'group': s['group_id'] == null ? null : groupRef(s['group_id'] as int),
        'photo_url': null,
        'fee_status': feeStatusOf(s),
      };

  Json? activeCardOf(int studentId) {
    final card = cards.where(
        (c) => c['student_id'] == studentId && c['status'] == 'active');
    return card.isEmpty ? null : cardJson(card.first);
  }

  Json cardJson(Json c) => {
        'id': c['id'],
        'card_uid': c['card_uid'],
        'status': c['status'],
        'registered_at': c['registered_at'],
        'disabled_at': c['disabled_at'],
        'disabled_reason': c['disabled_reason'],
      };

  Json studentDetailJson(Json s) => {
        ...studentSummaryJson(s),
        'speciality': specialityRef(s['speciality_id'] as int, withName: true),
        'is_active': s['is_active'],
        'fees': feesFor(s),
        'active_card': activeCardOf(s['id'] as int),
        'manual_entries_this_month': asInt(s['id']) % 5 == 0 ? 4 : asInt(s['id']) % 3,
        'campus_days_this_month':
            campusDays(s['id'] as int, toApiMonth(today))['count'],
      };

  List<Json> courseAttendance(int studentId) {
    final student = byId(students, studentId, 'Student');
    final byCourse = <int, List<int>>{};
    for (final session in sessions) {
      if (session['group']['id'] != student['group_id']) continue;
      if (session['lecturer_absent'] == true) continue;
      final courseId = session['course']['id'] as int;
      final stats = byCourse.putIfAbsent(courseId, () => [0, 0]);
      stats[1]++;
      final present = (session['records'] as List).any((r) =>
          r['student']['id'] == studentId && r['status'] == 'present');
      if (present) stats[0]++;
    }
    return [
      for (final e in byCourse.entries)
        {
          'course': courseRef(e.key, withTitle: true),
          'sessions_present': e.value[0],
          'sessions_held': e.value[1],
          'attendance_pct': e.value[1] == 0
              ? 0.0
              : double.parse((e.value[0] * 100 / e.value[1]).toStringAsFixed(1)),
        }
    ];
  }

  Json campusDays(int studentId, String month) {
    final parts = month.split('-');
    final year = int.parse(parts[0]);
    final m = int.parse(parts[1]);
    final days = <String>[];
    for (var d = DateTime(year, m, 1); d.month == m; d = d.add(const Duration(days: 1))) {
      if (d.isAfter(today)) break;
      if (d.weekday >= DateTime.saturday) continue;
      if (hash(studentId, d.day + d.month * 31) % 10 < 8) days.add(toApiDate(d));
    }
    return {'month': month, 'days': days, 'count': days.length};
  }

  // ---- Exams --------------------------------------------------------------
  Json eligibilityFor(Json student, Json exam) {
    final examDate = DateTime.parse(exam['exam_date'] as String);
    final plan = feePlanFor(student);
    final dueByExam = asList(plan['installments'], (j) => j)
        .where((i) => !DateTime.parse(i['due_date'] as String).isAfter(examDate))
        .fold<int>(0, (sum, i) => sum + asInt(i['amount']));
    final paid = asInt(student['amount_paid']);
    final feesOk = paid >= dueByExam;
    final courseId = exam['course_id'] as int;
    final att = courseAttendance(student['id'] as int)
        .where((a) => a['course']['id'] == courseId);
    final pct = att.isEmpty ? 100.0 : asDouble(att.first['attendance_pct']);
    final attendanceOk = pct >= 75;
    final override = overrides.where(
        (o) => o['exam_id'] == exam['id'] && o['student_id'] == student['id']);
    String? reason;
    if (!feesOk) {
      reason = 'fees: ${dueByExam - paid} left';
    } else if (!attendanceOk) {
      reason = 'attendance ${pct.toStringAsFixed(0)}%';
    }
    return {
      'exam_id': exam['id'],
      'course': courseRef(courseId),
      'exam_date': exam['exam_date'],
      'is_eligible': (feesOk && attendanceOk) || override.isNotEmpty,
      'fees_ok': feesOk,
      'attendance_pct': pct,
      'attendance_ok': attendanceOk,
      'reason': reason,
      'override': override.isEmpty ? null : override.first,
    };
  }

  Json examJson(Json exam) {
    final scans = examScans.where((s) => s['exam_id'] == exam['id']).toList();
    final eligible = scans.where((s) => eligibilityFor(
            byId(students, s['student_id'] as int, 'Student'), exam)['is_eligible'] ==
        true);
    return {
      'id': exam['id'],
      'course': courseRef(exam['course_id'] as int, withTitle: true),
      'exam_date': exam['exam_date'],
      'hall': exam['hall'],
      'device': exam['device_id'] == null ? null : deviceRef(exam['device_id'] as int),
      'scanned_count': scans.length,
      'eligible_count': eligible.length,
    };
  }

  // ---- Seed ---------------------------------------------------------------
  void _seed() {
    users.addAll([
      {'id': 1, 'full_name': 'Jean Admin', 'email': 'admin@school.cm', 'role': 'super_admin'},
      {'id': 2, 'full_name': 'Finance Officer', 'email': 'finance@school.cm', 'role': 'finance'},
      {'id': 3, 'full_name': 'Academic Officer', 'email': 'academic@school.cm', 'role': 'academic'},
    ]);
    for (var i = 1; i <= 5; i++) {
      levels.add({'id': i, 'name': 'Level $i'});
    }
    specialities.addAll([
      {'id': 1, 'code': 'SWE', 'name': 'Software Engineering'},
      {'id': 2, 'code': 'NET', 'name': 'Networks and Telecoms'},
    ]);
    lecturers.addAll([
      {'id': 1, 'full_name': 'Dr Ngono Paul', 'email': 'ngono@school.cm', 'phone': '+237 690 00 00 01', 'card_uid': '04CC1101', 'is_archived': false},
      {'id': 2, 'full_name': 'Dr Lecturer', 'email': 'lect@school.cm', 'phone': '+237 690 00 00 02', 'card_uid': '04CC1122', 'is_archived': false},
      {'id': 3, 'full_name': 'Mme Fotso Clarisse', 'email': 'fotso@school.cm', 'phone': '+237 690 00 00 03', 'card_uid': '04CC1133', 'is_archived': false},
      {'id': 4, 'full_name': 'M. Tchamba Eric', 'email': 'tchamba@school.cm', 'phone': '+237 690 00 00 04', 'card_uid': '04CC1144', 'is_archived': false},
    ]);
    void course(int id, String code, String title, int level, int spec) =>
        courses.add({
          'id': id,
          'code': code,
          'title': title,
          'level': levelRef(level),
          'speciality': specialityRef(spec),
          'semester': 1,
          'is_archived': false,
        });
    course(1, 'SWE1101', 'Introduction to Programming', 1, 1);
    course(2, 'MAT1102', 'Discrete Mathematics', 1, 1);
    course(3, 'SWE2201', 'Data Structures', 2, 1);
    course(4, 'SWE2202', 'Databases', 2, 1);
    course(5, 'CS4110', 'Compiler Construction', 2, 1);
    course(6, 'NET2201', 'Computer Networks', 2, 2);
    course(7, 'NET2202', 'Signals and Systems', 2, 2);

    final y = academicStartYear;
    for (final level in [1, 2, 3]) {
      for (final spec in [1, 2]) {
        final per = 80000 + level * 20000;
        feePlans.add({
          'id': feePlans.length + 1,
          'academic_year': academicYear,
          'level': levelRef(level),
          'speciality': specialityRef(spec),
          'total_amount': per * 3,
          'grace_days': 7,
          'installments': [
            {'number': 1, 'amount': per, 'due_date': '$y-10-15'},
            {'number': 2, 'amount': per, 'due_date': '${y + 1}-01-15'},
            {'number': 3, 'amount': per, 'due_date': '${y + 1}-03-15'},
          ],
        });
      }
    }

    void group(int id, String name, int level, int spec, List<List<int>> assignments, int deviceId, String deviceCode) =>
        groups.add({
          'id': id,
          'name': name,
          'academic_year': academicYear,
          'level': levelRef(level),
          'speciality': specialityRef(spec),
          'delegate': null,
          'assistant': null,
          'courses': [
            for (final a in assignments)
              {'course': courseRef(a[0]), 'lecturer': lecturerRef(a[1])},
          ],
          'students_count': 0,
          'device': {'id': deviceId, 'device_code': deviceCode},
        });
    group(1, 'L1 SWE A', 1, 1, [[1, 1], [2, 3]], 7, 'ATT-L1SWE-A');
    group(4, 'L2 SWE A', 2, 1, [[3, 2], [4, 4], [5, 2]], 6, 'ATT-L2SWE-A');
    group(5, 'L2 NET A', 2, 2, [[6, 4], [7, 3]], 8, 'ATT-L2NET-A');

    const first = ['Aminatou', 'Boris', 'Chantal', 'Didier', 'Estelle', 'Fabrice', 'Grace', 'Hervé', 'Inès', 'Jules', 'Kevin', 'Linda', 'Moussa', 'Nadège', 'Olivier', 'Prisca'];
    const last = ['Ndongo', 'Mbarga', 'Fotso', 'Tchoumi', 'Abena', 'Bello', 'Nkeng', 'Etoa', 'Manga', 'Hamadou', 'Kamga'];
    const paidOptions = [300000, 200000, 100000, 50000, 250000, 0, 150000, 200000];
    const groupCycle = [1, 4, 5];
    for (var i = 0; i < 48; i++) {
      final g = groups.firstWhere((e) => e['id'] == groupCycle[i % 3]);
      final level = g['level']['id'] as int;
      final plan = feePlans.firstWhere((p) =>
          p['level']['id'] == level && p['speciality']['id'] == g['speciality']['id']);
      final paid = min(asInt(plan['total_amount']), paidOptions[i % 8]);
      students.add({
        'id': i + 1,
        'matricule': 'ICTU2024${1001 + i}',
        'full_name': '${first[i % first.length]} ${last[(i * 7) % last.length]}',
        'level_id': level,
        'speciality_id': g['speciality']['id'],
        'group_id': g['id'],
        'is_active': true,
        'amount_paid': paid,
      });
      var left = paid;
      var k = 0;
      while (left > 0) {
        final amount = min(100000, left);
        payments.add({
          'id': payments.length + 1,
          'student_id': i + 1,
          'amount': amount,
          'payment_date': toApiDate(DateTime(y, 10, 1).add(Duration(days: 35 * k))),
          'receipt_no': 'R-${5000 + payments.length}',
          'import_id': 7,
        });
        left -= amount;
        k++;
      }
      final uid = (0x04A10000 + i * 7919).toRadixString(16).toUpperCase().padLeft(8, '0');
      if (i % 9 == 0) {
        cards.add({
          'id': cards.length + 1,
          'student_id': i + 1,
          'card_uid': (0x04FF0000 + i).toRadixString(16).toUpperCase().padLeft(8, '0'),
          'status': 'disabled',
          'registered_at': toApiDateTime(DateTime(y, 9, 1, 10)),
          'disabled_at': toApiDateTime(DateTime(y, 10, 1, 8)),
          'disabled_reason': 'lost',
        });
      }
      if (i % 11 != 4) {
        cards.add({
          'id': cards.length + 1,
          'student_id': i + 1,
          'card_uid': uid,
          'status': 'active',
          'registered_at': toApiDateTime(DateTime(y, 10, 2, 9, 14)),
          'disabled_at': null,
          'disabled_reason': null,
        });
      }
    }
    for (final g in groups) {
      final members = students.where((s) => s['group_id'] == g['id']).toList();
      g['students_count'] = members.length;
      g['delegate'] = studentRef(members[0]['id'] as int);
      g['assistant'] = studentRef(members[1]['id'] as int);
    }

    final lastSync = toApiDateTime(today.subtract(const Duration(days: 1)).add(const Duration(hours: 18, minutes: 2)));
    devices.addAll([
      {'id': 1, 'device_code': 'GATE-01', 'device_type': 'gate', 'mode': 'gate', 'group': null, 'is_active': true, 'last_sync_at': lastSync, 'is_online': true},
      {'id': 3, 'device_code': 'ADMIN-01', 'device_type': 'admin', 'mode': 'registration', 'group': null, 'is_active': true, 'last_sync_at': lastSync, 'is_online': true},
      {'id': 6, 'device_code': 'ATT-L2SWE-A', 'device_type': 'attendance', 'mode': 'attendance', 'group': groupRef(4), 'is_active': true, 'last_sync_at': lastSync, 'is_online': true},
      {'id': 7, 'device_code': 'ATT-L1SWE-A', 'device_type': 'attendance', 'mode': 'attendance', 'group': groupRef(1), 'is_active': true, 'last_sync_at': toApiDateTime(today.subtract(const Duration(days: 3))), 'is_online': false},
      {'id': 8, 'device_code': 'ATT-L2NET-A', 'device_type': 'attendance', 'mode': 'exam', 'group': groupRef(5), 'is_active': true, 'last_sync_at': lastSync, 'is_online': true},
    ]);

    var sessionId = 301;
    for (var back = 20; back >= 0; back--) {
      final day = today.subtract(Duration(days: back));
      if (day.weekday >= DateTime.saturday) continue;
      for (final g in groups) {
        final assignments = g['courses'] as List;
        final a = assignments[back % assignments.length] as Map;
        final gid = g['id'] as int;
        final lecturerAbsent = hash(back, gid) % 13 == 0;
        final records = <Json>[];
        if (!lecturerAbsent) {
          for (final s in students.where((s) => s['group_id'] == gid)) {
            final sid = s['id'] as int;
            final rate = sid % 6 == 0 ? 55 : 90;
            final present = hash(sid, sessionId) % 100 < rate;
            final manual = present && hash(sessionId, sid) % 17 == 0;
            records.add({
              'student': studentRef(sid),
              'status': present ? 'present' : 'absent',
              'method': present ? (manual ? 'manual' : 'card') : null,
              'marked_at': present
                  ? toApiDateTime(day.add(Duration(hours: 8, minutes: hash(sid, back) % 50)))
                  : null,
            });
          }
        }
        sessions.add({
          'id': sessionId++,
          'session_date': toApiDate(day),
          'group': groupRef(gid),
          'course': Map<String, dynamic>.from(a['course'] as Map),
          'lecturer': Map<String, dynamic>.from(a['lecturer'] as Map),
          'opened_by_role': back % 5 == 0 ? 'assistant' : 'delegate',
          'lecturer_absent': lecturerAbsent,
          'is_confirmed': back > 0,
          'present_count': records.where((r) => r['status'] == 'present').length,
          'absent_count': records.where((r) => r['status'] == 'absent').length,
          'manual_marks': records.where((r) => r['method'] == 'manual').length,
          'records': records,
        });
      }
    }

    exams.addAll([
      {'id': 3, 'course_id': 5, 'exam_date': toApiDate(today.add(const Duration(days: 20))), 'hall': 'Hall B', 'device_id': 6},
      {'id': 4, 'course_id': 6, 'exam_date': toApiDate(today), 'hall': 'Amphi 300', 'device_id': 8},
    ]);
    final netStudents = students.where((s) => s['group_id'] == 5).take(12).toList();
    for (var k = 0; k < netStudents.length; k++) {
      examScans.add({
        'exam_id': 4,
        'student_id': netStudents[k]['id'],
        'scanned_at': toApiDateTime(today.add(Duration(hours: 7, minutes: 30 + k * 2))),
      });
    }

    final yesterday = today.subtract(const Duration(days: 1));
    alerts.addAll([
      {'id': 77, 'alert_type': 'two_classes_same_time', 'student': studentRef(12), 'card_uid': activeCardOf(12)?['card_uid'], 'details': {'sessions': [301, 305], 'time': toApiDateTime(yesterday.add(const Duration(hours: 8, minutes: 5)))}, 'created_at': toApiDateTime(yesterday.add(const Duration(hours: 18, minutes: 6))), 'reviewed_at': null},
      {'id': 78, 'alert_type': 'double_gate_scan', 'student': studentRef(7), 'card_uid': activeCardOf(7)?['card_uid'], 'details': {'device_code': 'GATE-01', 'first_scan': toApiDateTime(today.add(const Duration(hours: 7, minutes: 42))), 'second_scan': toApiDateTime(today.add(const Duration(hours: 7, minutes: 45)))}, 'created_at': toApiDateTime(today.add(const Duration(hours: 7, minutes: 46))), 'reviewed_at': null},
      {'id': 79, 'alert_type': 'manual_entry_limit', 'student': studentRef(10), 'card_uid': null, 'details': {'month': toApiMonth(today), 'manual_entries': 4, 'limit': 3}, 'created_at': toApiDateTime(yesterday.add(const Duration(hours: 18))), 'reviewed_at': null},
      {'id': 70, 'alert_type': 'double_gate_scan', 'student': studentRef(3), 'card_uid': activeCardOf(3)?['card_uid'], 'details': {'device_code': 'GATE-01'}, 'created_at': toApiDateTime(today.subtract(const Duration(days: 4))), 'reviewed_at': toApiDateTime(today.subtract(const Duration(days: 3)))},
    ]);

    imports.addAll([
      {'id': 9, 'import_type': 'payments', 'file_name': 'payments_nov.xlsx', 'uploaded_by': {'id': 2, 'full_name': 'Finance Officer'}, 'rows_ok': 118, 'rows_rejected': 2, 'created_at': toApiDateTime(today.subtract(const Duration(days: 2, hours: -9)))},
      {'id': 7, 'import_type': 'students', 'file_name': 'students_2026.xlsx', 'uploaded_by': {'id': 1, 'full_name': 'Jean Admin'}, 'rows_ok': 48, 'rows_rejected': 0, 'created_at': toApiDateTime(DateTime(y, 9, 20, 10))},
    ]);
  }

  /// Random hex id used for import previews and new cards.
  String randomHex(int length) => List.generate(
      length, (_) => _random.nextInt(16).toRadixString(16)).join().toUpperCase();
}
