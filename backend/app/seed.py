"""Demo data mirroring the Flutter mock backend (lib/core/mock/mock_db.dart)."""
from __future__ import annotations

from datetime import date, datetime, timedelta

from .extensions import db
from .models import (
    AdminUser,
    Alert,
    AttendanceRecord,
    AttendanceSession,
    CampusPresence,
    Card,
    Course,
    Device,
    Exam,
    ExamScan,
    FeeInstallment,
    FeePlan,
    GateLog,
    Group,
    GroupCourse,
    Import,
    Lecturer,
    Level,
    Payment,
    Speciality,
    Student,
)
from .security import hash_password, new_device_key
from .services.school import FeeCalculator, eligibility_for
from .utils import academic_year_of, now, today


def _hash(a: int, b: int) -> int:
    return ((a * 73856093) ^ (b * 19349663)) & 0x7FFFFFFF


def seed() -> dict[str, str]:
    t = today()
    year = academic_year_of(t)
    y = int(year[:4])
    pw = hash_password("password")

    users = [
        AdminUser(full_name="Jean Admin", email="admin@school.cm", role="super_admin", password_hash=pw),
        AdminUser(full_name="Finance Officer", email="finance@school.cm", role="finance", password_hash=pw),
        AdminUser(full_name="Academic Officer", email="academic@school.cm", role="academic", password_hash=pw),
    ]
    db.session.add_all(users)
    levels = [Level(id=i, name=f"Level {i}") for i in range(1, 6)]
    swe = Speciality(id=1, code="SWE", name="Software Engineering")
    net = Speciality(id=2, code="NET", name="Networks and Telecoms")
    db.session.add_all(levels + [swe, net])
    lecturers = [
        Lecturer(id=1, full_name="Dr Ngono Paul", email="ngono@school.cm", phone="+237 690 00 00 01", card_uid="04CC1101"),
        Lecturer(id=2, full_name="Dr Lecturer", email="lect@school.cm", phone="+237 690 00 00 02", card_uid="04CC1122"),
        Lecturer(id=3, full_name="Mme Fotso Clarisse", email="fotso@school.cm", phone="+237 690 00 00 03", card_uid="04CC1133"),
        Lecturer(id=4, full_name="M. Tchamba Eric", email="tchamba@school.cm", phone="+237 690 00 00 04", card_uid="04CC1144"),
    ]
    db.session.add_all(lecturers)
    courses = {
        cid: Course(id=cid, code=code, title=title, level_id=lvl, speciality_id=spec, semester=1)
        for cid, code, title, lvl, spec in [
            (1, "SWE1101", "Introduction to Programming", 1, 1),
            (2, "MAT1102", "Discrete Mathematics", 1, 1),
            (3, "SWE2201", "Data Structures", 2, 1),
            (4, "SWE2202", "Databases", 2, 1),
            (5, "CS4110", "Compiler Construction", 2, 1),
            (6, "NET2201", "Computer Networks", 2, 2),
            (7, "NET2202", "Signals and Systems", 2, 2),
        ]
    }
    db.session.add_all(courses.values())
    db.session.flush()

    for level in (1, 2, 3):
        for spec in (1, 2):
            per = 80000 + level * 20000
            plan = FeePlan(academic_year=year, level_id=level, speciality_id=spec,
                           total_amount=per * 3, grace_days=7)
            plan.installments = [
                FeeInstallment(number=1, amount=per, due_date=date(y, 10, 15)),
                FeeInstallment(number=2, amount=per, due_date=date(y + 1, 1, 15)),
                FeeInstallment(number=3, amount=per, due_date=date(y + 1, 3, 15)),
            ]
            db.session.add(plan)

    group_defs = [
        (1, "L1 SWE A", 1, 1, [(1, 1), (2, 3)]),
        (4, "L2 SWE A", 2, 1, [(3, 2), (4, 4), (5, 2)]),
        (5, "L2 NET A", 2, 2, [(6, 4), (7, 3)]),
    ]
    groups = {}
    for gid, name, level, spec, links in group_defs:
        g = Group(id=gid, name=name, academic_year=year, level_id=level, speciality_id=spec)
        g.course_links = [GroupCourse(course_id=c, lecturer_id=l) for c, l in links]
        db.session.add(g)
        groups[gid] = g
    db.session.flush()

    first = ["Aminatou", "Boris", "Chantal", "Didier", "Estelle", "Fabrice", "Grace", "Hervé",
             "Inès", "Jules", "Kevin", "Linda", "Moussa", "Nadège", "Olivier", "Prisca"]
    last = ["Ndongo", "Mbarga", "Fotso", "Tchoumi", "Abena", "Bello", "Nkeng", "Etoa", "Manga",
            "Hamadou", "Kamga"]
    paid_options = [300000, 200000, 100000, 50000, 250000, 0, 150000, 200000]
    cycle = [1, 4, 5]
    import_students = Import(import_type="students", file_name="students_demo.xlsx",
                             uploaded_by=users[0], rows_ok=48, rows_rejected=0,
                             created_at=datetime(y, 9, 20, 10))
    import_payments = Import(import_type="payments", file_name="payments_demo.xlsx",
                             uploaded_by=users[1], rows_ok=0, rows_rejected=2,
                             created_at=datetime.combine(t - timedelta(days=2), datetime.min.time()) + timedelta(hours=9))
    db.session.add_all([import_students, import_payments])
    db.session.flush()

    students = []
    receipt = 5000
    for i in range(48):
        g = groups[cycle[i % 3]]
        per = 80000 + g.level_id * 20000
        paid = min(per * 3, paid_options[i % 8])
        s = Student(id=i + 1, matricule=f"ICTU2024{1001 + i}",
                    full_name=f"{first[i % len(first)]} {last[(i * 7) % len(last)]}",
                    level_id=g.level_id, speciality_id=g.speciality_id, group_id=g.id,
                    created_at=datetime(y, 9, 20, 10))
        db.session.add(s)
        students.append(s)
        left, k = paid, 0
        while left > 0:
            amount = min(100000, left)
            paid_on = date(y, 10, 1) + timedelta(days=35 * k)
            if paid_on > t:
                paid_on = t
            db.session.add(Payment(student_id=s.id, amount=amount, payment_date=paid_on,
                                   academic_year=year, receipt_no=f"R-{receipt}",
                                   import_id=import_payments.id))
            import_payments.rows_ok += 1
            receipt += 1
            left -= amount
            k += 1
        if i % 9 == 0:
            db.session.add(Card(student_id=s.id, card_uid=f"{0x04FF0000 + i:08X}", status="disabled",
                                registered_at=datetime(y, 9, 1, 10), disabled_at=datetime(y, 10, 1, 8),
                                disabled_reason="lost"))
        if i % 11 != 4:
            db.session.add(Card(student_id=s.id, card_uid=f"{0x04A10000 + i * 7919:08X}",
                                status="active", registered_at=datetime(y, 10, 2, 9, 14)))
    db.session.flush()
    for g in groups.values():
        members = [s for s in students if s.group_id == g.id]
        g.delegate_student_id, g.assistant_student_id = members[0].id, members[1].id

    keys = {}
    device_defs = [
        ("GATE-01", "gate", "gate", None),
        ("ADMIN-01", "admin", "registration", None),
        ("ATT-L2SWE-A", "attendance", "attendance", 4),
        ("ATT-L1SWE-A", "attendance", "attendance", 1),
        ("ATT-L2NET-A", "attendance", "exam", 5),
    ]
    devices = {}
    for code, dtype, mode, gid in device_defs:
        key, key_hash = new_device_key()
        keys[code] = key
        d = Device(device_code=code, device_type=dtype, mode=mode, group_id=gid,
                   api_key_hash=key_hash, last_sync_at=datetime.combine(t - timedelta(days=1), datetime.min.time()) + timedelta(hours=18, minutes=2))
        db.session.add(d)
        devices[code] = d
    db.session.flush()
    group_device = {1: devices["ATT-L1SWE-A"], 4: devices["ATT-L2SWE-A"], 5: devices["ATT-L2NET-A"]}

    # Attendance sessions over the last 4 weeks (weekdays only).
    session_no = 0
    for back in range(27, -1, -1):
        day = t - timedelta(days=back)
        if day.weekday() >= 5:
            continue
        for gid, g in groups.items():
            links = g.course_links
            link = links[back % len(links)]
            absent = _hash(back, gid) % 13 == 0
            start = datetime.combine(day, datetime.min.time()) + timedelta(hours=8)
            session_no += 1
            s = AttendanceSession(
                device_id=group_device[gid].id, client_ref=f"seed-{session_no}",
                session_date=day, started_at=start, group_id=gid, course_id=link.course_id,
                lecturer_id=link.lecturer_id,
                opened_by_role="assistant" if back % 5 == 0 else "delegate",
                lecturer_absent=absent, is_confirmed=back > 0,
            )
            db.session.add(s)
            db.session.flush()
            if absent:
                continue
            for st in (m for m in students if m.group_id == gid):
                rate = 55 if st.id % 6 == 0 else 90
                present = _hash(st.id, session_no) % 100 < rate
                manual = present and _hash(session_no, st.id) % 17 == 0
                db.session.add(AttendanceRecord(
                    session_id=s.id, student_id=st.id,
                    status="present" if present else "absent",
                    method=("manual" if manual else "card") if present else None,
                    marked_at=start + timedelta(minutes=_hash(st.id, back) % 50) if present else None,
                ))

    # Gate entries for the last 10 days.
    gate = devices["GATE-01"]
    for back in range(9, -1, -1):
        day = t - timedelta(days=back)
        if day.weekday() >= 5:
            continue
        for st in students:
            if _hash(st.id, day.day + day.month * 31) % 10 >= 8:
                continue
            at = datetime.combine(day, datetime.min.time()) + timedelta(hours=7, minutes=_hash(st.id, back) % 55)
            manual = _hash(back, st.id) % 23 == 0
            db.session.add(GateLog(device_id=gate.id, student_id=st.id, matricule=st.matricule,
                                   method="manual" if manual else "card", signal="OK",
                                   counts_toward_limit=False, scanned_at=at))
            db.session.add(CampusPresence(student_id=st.id, presence_date=day, first_seen_at=at,
                                          method="manual" if manual else "card", device_id=gate.id))

    exam_future = Exam(course_id=5, exam_date=t + timedelta(days=20), hall="Hall B",
                       device_id=devices["ATT-L2SWE-A"].id, created_by_id=1)
    exam_today = Exam(course_id=6, exam_date=t, hall="Amphi 300",
                      device_id=devices["ATT-L2NET-A"].id, created_by_id=1)
    db.session.add_all([exam_future, exam_today])
    db.session.flush()
    calc = FeeCalculator(on=t)
    for k, st in enumerate([s for s in students if s.group_id == 5][:12]):
        e = eligibility_for(st, exam_today, calc)
        db.session.add(ExamScan(
            exam_id=exam_today.id, student_id=st.id, device_id=devices["ATT-L2NET-A"].id,
            client_ref=f"seed-exam-{k}",
            scanned_at=datetime.combine(t, datetime.min.time()) + timedelta(hours=7, minutes=30 + 2 * k),
            is_eligible=e["is_eligible"], reason=None if e["is_eligible"] else e["reason"],
        ))

    yesterday = datetime.combine(t - timedelta(days=1), datetime.min.time())
    midnight = datetime.combine(t, datetime.min.time())
    db.session.add_all([
        Alert(alert_type="two_classes_same_time", student_id=12, card_uid=None,
              details={"sessions": [1, 2], "time": (yesterday + timedelta(hours=8, minutes=5)).isoformat()},
              dedupe_key="seed-1", created_at=yesterday + timedelta(hours=18, minutes=6)),
        Alert(alert_type="double_gate_scan", student_id=7, card_uid=f"{0x04A10000 + 6 * 7919:08X}",
              details={"device_code": "GATE-01",
                       "first_scan": (midnight + timedelta(hours=7, minutes=42)).isoformat(),
                       "second_scan": (midnight + timedelta(hours=7, minutes=45)).isoformat()},
              dedupe_key="seed-2", created_at=midnight + timedelta(hours=7, minutes=46)),
        Alert(alert_type="manual_entry_limit", student_id=10, card_uid=None,
              details={"month": t.strftime("%Y-%m"), "manual_entries": 4, "limit": 3},
              dedupe_key="seed-3", created_at=yesterday + timedelta(hours=18)),
        Alert(alert_type="double_gate_scan", student_id=3, card_uid=None,
              details={"device_code": "GATE-01"}, dedupe_key="seed-4",
              created_at=midnight - timedelta(days=4), reviewed_at=midnight - timedelta(days=3),
              reviewed_by_id=1),
    ])
    db.session.commit()
    return keys
