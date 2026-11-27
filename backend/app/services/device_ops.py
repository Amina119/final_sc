"""What devices send and receive: attendance sessions (APP-20), exam scans
(APP-33, APP-36), card registration taps (APP-30) and sync-down (APP-23)."""
from __future__ import annotations

from datetime import datetime, timedelta

from flask import current_app
from sqlalchemy import func

from ..errors import BusinessRule, NotFound, ValidationError
from ..extensions import db
from ..models import (
    AttendanceRecord,
    AttendanceSession,
    Card,
    CardRegistration,
    Course,
    Device,
    Exam,
    GateLog,
    Group,
    GroupCourse,
    Lecturer,
    Student,
)
from ..utils import academic_year_of, fmt_date, fmt_dt, now, parse_date, parse_datetime, today
from . import alerts
from .gate import active_card, card_in_use, normalize_uid
from .school import FeeCalculator, eligibility_for, group_students


# ---- Student lookup -----------------------------------------------------------------


def find_student(item: dict) -> tuple[Student | None, str | None]:
    """Finds a student from student_id, card_uid or matricule.
    Returns (student, problem) where problem is UNKNOWN/DISABLED."""
    if item.get("student_id") not in (None, ""):
        student = db.session.get(Student, int(item["student_id"]))
        return (student, None) if student else (None, "UNKNOWN")
    uid = normalize_uid(item.get("card_uid"))
    if uid:
        card = db.session.scalar(db.select(Card).where(Card.card_uid == uid))
        if card is None:
            return None, "UNKNOWN"
        if card.status != "active":
            return card.student, "DISABLED"
        return card.student, None
    matricule = str(item.get("matricule") or "").strip()
    if matricule:
        student = db.session.scalar(
            db.select(Student).where(func.lower(Student.matricule) == matricule.lower())
        )
        return (student, None) if student else (None, "UNKNOWN")
    raise ValidationError("student_id, card_uid or matricule is required")


# ---- Attendance sessions ---------------------------------------------------------------


def save_session(device: Device, data: dict) -> tuple[AttendanceSession, bool, list]:
    """Creates or updates a session from an attendance device.

    Idempotent on (device, client_ref): a repeated upload updates the same
    session and its records instead of creating duplicates.
    Returns (session, created, rejected_records).
    """
    if device.group_id is None:
        raise BusinessRule("This device is not assigned to a group")
    client_ref = str(data.get("client_ref") or "").strip()
    if not client_ref:
        raise ValidationError("client_ref is required", {"client_ref": "required"})

    course = None
    if data.get("course_id") not in (None, ""):
        course = db.session.get(Course, int(data["course_id"]))
    elif data.get("course_code"):
        course = db.session.scalar(db.select(Course).where(Course.code == data["course_code"]))
    if course is None:
        raise ValidationError("Unknown course", {"course_id": "unknown"})

    lecturer = None
    if data.get("lecturer_id") not in (None, ""):
        lecturer = db.session.get(Lecturer, int(data["lecturer_id"]))
    elif data.get("lecturer_card_uid"):
        lecturer = db.session.scalar(
            db.select(Lecturer).where(
                Lecturer.card_uid == normalize_uid(data["lecturer_card_uid"])
            )
        )
    if lecturer is None:
        link = db.session.get(GroupCourse, (device.group_id, course.id))
        lecturer = link.lecturer if link else None

    session = db.session.scalar(
        db.select(AttendanceSession).where(
            AttendanceSession.device_id == device.id,
            AttendanceSession.client_ref == client_ref,
        )
    )
    created = session is None
    if created:
        session = AttendanceSession(device_id=device.id, client_ref=client_ref)
        db.session.add(session)

    session.session_date = parse_date(data.get("session_date"), "session_date")
    session.started_at = parse_datetime(data.get("started_at"), "started_at", required=False)
    session.group_id = device.group_id
    session.course_id = course.id
    session.lecturer_id = lecturer.id if lecturer else None
    role = data.get("opened_by_role")
    if role not in (None, "delegate", "assistant", "lecturer"):
        raise ValidationError("opened_by_role must be delegate, assistant or lecturer")
    session.opened_by_role = role
    opener_uid = normalize_uid(data.get("opened_by_card_uid"))
    if opener_uid:
        opener = db.session.scalar(db.select(Card).where(Card.card_uid == opener_uid))
        session.opened_by_student_id = opener.student_id if opener else None
    session.lecturer_absent = bool(data.get("lecturer_absent", False))
    session.is_confirmed = bool(data.get("is_confirmed", False))
    db.session.flush()

    existing = {r.student_id: r for r in session.records}
    rejected = []
    for index, item in enumerate(data.get("records") or []):
        try:
            student, problem = find_student(item)
        except ValidationError as e:
            rejected.append({"index": index, "error": e.message})
            continue
        if student is None:
            rejected.append({"index": index, "error": "unknown student"})
            continue
        status = item.get("status", "present")
        if status not in ("present", "absent"):
            rejected.append({"index": index, "error": "status must be present or absent"})
            continue
        method = item.get("method") or ("card" if item.get("card_uid") else "manual")
        record = existing.get(student.id)
        if record is None:
            record = AttendanceRecord(session_id=session.id, student_id=student.id)
            db.session.add(record)
            existing[student.id] = record
        record.status = status
        record.method = method if status == "present" else None
        record.marked_at = (
            parse_datetime(item.get("marked_at"), "marked_at", required=False)
            if status == "present"
            else None
        )

    # A confirmed session lists every student of the group.
    if session.is_confirmed and not session.lecturer_absent:
        for student in group_students(device.group_id):
            if student.id not in existing:
                record = AttendanceRecord(
                    session_id=session.id, student_id=student.id, status="absent"
                )
                db.session.add(record)
                existing[student.id] = record
    db.session.flush()
    _check_two_classes(session)
    return session, created, rejected


def _check_two_classes(session: AttendanceSession) -> None:
    """Same card marked present in two classes at the same time."""
    window = timedelta(minutes=current_app.config["TWO_CLASSES_MINUTES"])
    for record in session.records:
        if record.status != "present" or record.method != "card" or record.marked_at is None:
            continue
        other = db.session.scalar(
            db.select(AttendanceRecord)
            .join(AttendanceSession, AttendanceRecord.session_id == AttendanceSession.id)
            .where(
                AttendanceRecord.student_id == record.student_id,
                AttendanceRecord.session_id != session.id,
                AttendanceRecord.status == "present",
                AttendanceRecord.method == "card",
                AttendanceSession.group_id != session.group_id,
                AttendanceRecord.marked_at >= record.marked_at - window,
                AttendanceRecord.marked_at <= record.marked_at + window,
            )
        )
        if other is None:
            continue
        ids = sorted([session.id, other.session_id])
        card = active_card(record.student_id)
        alerts.raise_alert(
            alerts.TWO_CLASSES_SAME_TIME,
            student_id=record.student_id,
            card_uid=card.card_uid if card else None,
            details={"sessions": ids, "time": record.marked_at.isoformat()},
            dedupe_key=f"tcs:{ids[0]}:{ids[1]}:{record.student_id}",
        )


# ---- Exams ------------------------------------------------------------------------------


def device_exams(device: Device, on) -> list[Exam]:
    return db.session.scalars(
        db.select(Exam).where(Exam.device_id == device.id, Exam.exam_date == on).order_by(Exam.id)
    ).all()


def is_enrolled(student: Student, course: Course) -> bool:
    if student.group_id is not None:
        if db.session.get(GroupCourse, (student.group_id, course.id)) is not None:
            return True
    return student.level_id == course.level_id and student.speciality_id == course.speciality_id


def exam_check(device: Device, data: dict) -> dict:
    """Eligibility for one scan at the exam hall, saved as an exam scan."""
    from ..models import ExamScan

    scanned_at = parse_datetime(data.get("scanned_at"), "scanned_at", required=False) or now()
    client_ref = str(data.get("client_ref") or "").strip() or None
    if client_ref:
        previous = db.session.scalar(
            db.select(ExamScan).where(
                ExamScan.device_id == device.id, ExamScan.client_ref == client_ref
            )
        )
        if previous is not None:
            return {
                "signal": "ELIGIBLE" if previous.is_eligible else "NOT_ELIGIBLE",
                "duplicate": True,
                "exam_id": previous.exam_id,
                "is_eligible": previous.is_eligible,
                "reason": previous.reason,
            }

    if data.get("exam_id") not in (None, ""):
        exam = db.session.get(Exam, int(data["exam_id"]))
        if exam is None:
            raise NotFound("Exam not found")
    else:
        exams = device_exams(device, scanned_at.date())
        if not exams:
            raise BusinessRule("No exam assigned to this device today")
        if len(exams) > 1:
            raise ValidationError("Several exams today on this device: send exam_id")
        exam = exams[0]

    student, problem = find_student(data)
    if student is None or problem == "UNKNOWN":
        return {"signal": "UNKNOWN", "duplicate": False, "exam_id": exam.id, "student": None,
                "message": "Unknown card or matricule"}
    if problem == "DISABLED":
        return {"signal": "DISABLED", "duplicate": False, "exam_id": exam.id,
                "student": {"id": student.id, "matricule": student.matricule,
                            "full_name": student.full_name},
                "message": "Card disabled"}

    calc = FeeCalculator(academic_year=academic_year_of(exam.exam_date))
    result = eligibility_for(student, exam, calc)
    if not is_enrolled(student, exam.course) and result["override"] is None:
        result.update(is_eligible=False, reason="not enrolled in this course")

    scan = ExamScan(
        exam_id=exam.id,
        student_id=student.id,
        device_id=device.id,
        client_ref=client_ref,
        scanned_at=scanned_at,
        is_eligible=result["is_eligible"],
        reason=None if result["is_eligible"] else result["reason"],
        override_applied=result["override"] is not None,
    )
    db.session.add(scan)
    db.session.flush()
    return {
        "signal": "ELIGIBLE" if result["is_eligible"] else "NOT_ELIGIBLE",
        "duplicate": False,
        "exam_id": exam.id,
        "hall": exam.hall,
        "student": {"id": student.id, "matricule": student.matricule,
                    "full_name": student.full_name, "photo_url": student.photo_url},
        **{k: result[k] for k in ("is_eligible", "fees_ok", "attendance_pct",
                                    "attendance_ok", "reason")},
        "override_applied": result["override"] is not None,
    }


# ---- Card registration --------------------------------------------------------------------


def expire_registrations() -> None:
    db.session.execute(
        db.update(CardRegistration)
        .where(CardRegistration.status == "pending", CardRegistration.expires_at < now())
        .values(status="expired", message="no card tapped in time")
    )


def pending_registration(device: Device) -> CardRegistration | None:
    expire_registrations()
    return db.session.scalar(
        db.select(CardRegistration)
        .where(CardRegistration.device_id == device.id, CardRegistration.status == "pending")
        .order_by(CardRegistration.created_at.desc())
    )


def complete_registration(device: Device, card_uid: str) -> CardRegistration:
    reg = pending_registration(device)
    if reg is None:
        raise BusinessRule("No card registration waiting on this device")
    uid = normalize_uid(card_uid)
    if not uid:
        raise ValidationError("card_uid is required", {"card_uid": "required"})
    reg.card_uid = uid
    if card_in_use(uid):
        reg.status, reg.message = "rejected", "card already in use"
        return reg
    stamp = now()
    for card in db.session.scalars(
        db.select(Card).where(Card.student_id == reg.student_id, Card.status == "active")
    ):
        card.status, card.disabled_at, card.disabled_reason = "disabled", stamp, "replaced"
    db.session.add(Card(student_id=reg.student_id, card_uid=uid, status="active", registered_at=stamp))
    reg.status, reg.message = "completed", None
    return reg


# ---- Sync-down ------------------------------------------------------------------------------


def _uids_by_student() -> dict[int, list[str]]:
    out: dict[int, list[str]] = {}
    for sid, uid in db.session.execute(
        db.select(Card.student_id, Card.card_uid).where(Card.status == "active")
    ):
        out.setdefault(sid, []).append(uid)
    return out


def _gate_payload() -> dict:
    calc = FeeCalculator()
    uids = _uids_by_student()
    students = db.session.scalars(
        db.select(Student).where(Student.is_active.is_(True)).order_by(Student.matricule)
    ).all()
    month_begin = datetime(today().year, today().month, 1)
    manual = dict(
        db.session.execute(
            db.select(GateLog.student_id, func.count())
            .where(
                GateLog.method == "manual",
                GateLog.counts_toward_limit.is_(True),
                GateLog.scanned_at >= month_begin,
            )
            .group_by(GateLog.student_id)
        ).all()
    )
    rows = []
    for s in students:
        fees = calc.fees(s)
        rows.append(
            {
                "id": s.id,
                "matricule": s.matricule,
                "full_name": s.full_name,
                "fee_status": fees["fee_status"],
                "amount_paid": fees["amount_paid"],
                "amount_left": fees["amount_left"],
                "amount_due_now": fees["amount_due_now"],
                "card_uids": uids.get(s.id, []),
                "manual_entries_this_month": manual.get(s.id, 0),
            }
        )
    disabled = db.session.scalars(db.select(Card.card_uid).where(Card.status != "active")).all()
    return {"students": rows, "disabled_cards": disabled}


def _attendance_payload(device: Device) -> dict:
    group: Group | None = device.group
    if group is None:
        return {"group": None, "students": [], "courses": [], "unlock_cards": []}
    uids = _uids_by_student()
    students = group_students(group.id)
    unlock = []
    for role, student in (("delegate", group.delegate), ("assistant", group.assistant)):
        if student is not None:
            for uid in uids.get(student.id, []):
                unlock.append({"card_uid": uid, "role": role, "student_id": student.id})
    courses = []
    for link in sorted(group.course_links, key=lambda link: link.course.code):
        if link.course.is_archived:
            continue
        lecturer = link.lecturer
        courses.append(
            {
                "id": link.course.id,
                "code": link.course.code,
                "title": link.course.title,
                "lecturer": None
                if lecturer is None
                else {"id": lecturer.id, "full_name": lecturer.full_name,
                      "card_uid": lecturer.card_uid},
            }
        )
        if lecturer is not None and lecturer.card_uid and not lecturer.is_archived:
            unlock.append(
                {"card_uid": lecturer.card_uid, "role": "lecturer", "lecturer_id": lecturer.id,
                 "course_id": link.course.id}
            )
    return {
        "group": {"id": group.id, "name": group.name},
        "students": [
            {"id": s.id, "matricule": s.matricule, "full_name": s.full_name,
             "card_uids": uids.get(s.id, [])}
            for s in students
        ],
        "courses": courses,
        "unlock_cards": unlock,
    }


def _exam_payload(device: Device) -> dict:
    """Today's and tomorrow's exams on this device, with each candidate's
    eligibility so the device also works offline."""
    uids = _uids_by_student()
    exams = db.session.scalars(
        db.select(Exam)
        .where(Exam.device_id == device.id, Exam.exam_date >= today(),
               Exam.exam_date <= today() + timedelta(days=1))
        .order_by(Exam.exam_date, Exam.id)
    ).all()
    out = []
    for exam in exams:
        calc = FeeCalculator(academic_year=academic_year_of(exam.exam_date))
        group_ids = [link.group_id for link in db.session.scalars(
            db.select(GroupCourse).where(GroupCourse.course_id == exam.course_id))]
        candidates = db.session.scalars(
            db.select(Student).where(
                Student.is_active.is_(True),
                Student.group_id.in_(group_ids)
                if group_ids
                else (Student.level_id == exam.course.level_id)
                & (Student.speciality_id == exam.course.speciality_id),
            ).order_by(Student.matricule)
        ).all()
        rows = []
        for s in candidates:
            e = eligibility_for(s, exam, calc)
            rows.append({
                "student_id": s.id, "matricule": s.matricule, "full_name": s.full_name,
                "card_uids": uids.get(s.id, []), "is_eligible": e["is_eligible"],
                "reason": None if e["is_eligible"] else e["reason"],
                "override_applied": e["override"] is not None,
            })
        out.append({
            "id": exam.id, "exam_date": fmt_date(exam.exam_date), "hall": exam.hall,
            "course": {"id": exam.course.id, "code": exam.course.code, "title": exam.course.title},
            "candidates": rows,
        })
    return {"exams": out}


def sync_down(device: Device) -> dict:
    payload = {
        "device": {
            "id": device.id,
            "device_code": device.device_code,
            "device_type": device.device_type,
            "mode": device.mode,
        },
        "generated_at": fmt_dt(now()),
        "settings": {
            "manual_entry_limit": current_app.config["MANUAL_ENTRY_LIMIT"],
            "attendance_min_pct": current_app.config["ATTENDANCE_MIN_PCT"],
        },
    }
    if device.mode == "gate":
        payload.update(_gate_payload())
    elif device.mode == "attendance":
        payload.update(_attendance_payload(device))
    elif device.mode == "exam":
        payload.update(_exam_payload(device))
    elif device.mode == "registration":
        reg = pending_registration(device)
        payload["pending_registration"] = None if reg is None else {
            "id": reg.id, "student": {"id": reg.student.id, "matricule": reg.student.matricule,
                                      "full_name": reg.student.full_name},
            "expires_at": fmt_dt(reg.expires_at),
        }
    stamp = now()
    device.last_sync_at = stamp
    device.sync_requested_at = None
    return payload


def sync_requested(device: Device) -> bool:
    """Admin pressed "Sync now", or it is an exam morning and the device has
    not synced yet today (APP-34)."""
    if device.sync_requested_at is not None:  # cleared by sync-down
        return True
    has_exam_today = db.session.scalar(
        db.select(Exam.id).where(Exam.device_id == device.id, Exam.exam_date == today())
    )
    if has_exam_today and (device.last_sync_at is None or device.last_sync_at.date() < today()):
        return True
    return False
