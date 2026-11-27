"""JSON shapes of the API (same as the Flutter models / mock backend)."""
from __future__ import annotations

from datetime import datetime, timedelta

from flask import current_app
from sqlalchemy import case, func

from ..extensions import db
from ..models import (
    AdminUser,
    Alert,
    AttendanceSession,
    Card,
    CardRegistration,
    Course,
    Device,
    Exam,
    ExamOverride,
    ExamScan,
    FeePlan,
    Group,
    Import,
    Lecturer,
    Level,
    Payment,
    Speciality,
    Student,
)
from ..utils import fmt_date, fmt_dt, now


# ---- References -------------------------------------------------------------------


def level_ref(level: Level | None):
    return {"id": level.id, "name": level.name} if level else None


def speciality_ref(spec: Speciality | None, with_name: bool = False):
    if spec is None:
        return None
    data = {"id": spec.id, "code": spec.code}
    if with_name:
        data["name"] = spec.name
    return data


def group_ref(group: Group | None):
    return {"id": group.id, "name": group.name} if group else None


def course_ref(course: Course | None, with_title: bool = False):
    if course is None:
        return None
    data = {"id": course.id, "code": course.code}
    if with_title:
        data["title"] = course.title
    return data


def person_ref(person: Lecturer | AdminUser | None):
    return {"id": person.id, "full_name": person.full_name} if person else None


def student_ref(student: Student | None):
    if student is None:
        return None
    return {"id": student.id, "matricule": student.matricule, "full_name": student.full_name}


def device_ref(device: Device | None):
    return {"id": device.id, "device_code": device.device_code} if device else None


# ---- Entities ---------------------------------------------------------------------


def user_json(user: AdminUser):
    return {"id": user.id, "full_name": user.full_name, "email": user.email, "role": user.role}


def student_summary(student: Student, calc) -> dict:
    return {
        "id": student.id,
        "matricule": student.matricule,
        "full_name": student.full_name,
        "level": level_ref(student.level),
        "speciality": speciality_ref(student.speciality),
        "group": group_ref(student.group),
        "photo_url": student.photo_url,
        "fee_status": calc.status(student),
    }


def card_json(card: Card | None):
    if card is None:
        return None
    return {
        "id": card.id,
        "card_uid": card.card_uid,
        "status": card.status,
        "registered_at": fmt_dt(card.registered_at),
        "disabled_at": fmt_dt(card.disabled_at),
        "disabled_reason": card.disabled_reason,
    }


def payment_json(p: Payment):
    return {
        "id": p.id,
        "amount": p.amount,
        "payment_date": fmt_date(p.payment_date),
        "receipt_no": p.receipt_no,
        "import_id": p.import_id,
    }


def course_json(c: Course):
    return {
        "id": c.id,
        "code": c.code,
        "title": c.title,
        "level": level_ref(c.level),
        "speciality": speciality_ref(c.speciality),
        "semester": c.semester,
        "is_archived": c.is_archived,
    }


def lecturer_json(l: Lecturer):
    return {
        "id": l.id,
        "full_name": l.full_name,
        "email": l.email,
        "phone": l.phone,
        "card_uid": l.card_uid,
        "is_archived": l.is_archived,
    }


def _students_count(group_id: int) -> int:
    return db.session.scalar(
        db.select(func.count()).select_from(Student).where(
            Student.group_id == group_id, Student.is_active.is_(True)
        )
    ) or 0


def group_summary(g: Group):
    return {
        "id": g.id,
        "name": g.name,
        "academic_year": g.academic_year,
        "level": level_ref(g.level),
        "speciality": speciality_ref(g.speciality),
        "students_count": _students_count(g.id),
    }


def group_detail(g: Group):
    device = db.session.scalar(
        db.select(Device)
        .where(Device.group_id == g.id, Device.is_active.is_(True))
        .order_by(Device.device_type != "attendance", Device.id)
    )
    return {
        **group_summary(g),
        "delegate": student_ref(g.delegate),
        "assistant": student_ref(g.assistant),
        "courses": [
            {"course": course_ref(link.course), "lecturer": person_ref(link.lecturer)}
            for link in sorted(g.course_links, key=lambda link: link.course.code)
        ],
        "device": device_ref(device),
    }


def fee_plan_json(p: FeePlan):
    return {
        "id": p.id,
        "academic_year": p.academic_year,
        "level": level_ref(p.level),
        "speciality": speciality_ref(p.speciality),
        "total_amount": p.total_amount,
        "grace_days": p.grace_days,
        "installments": [
            {"number": i.number, "amount": i.amount, "due_date": fmt_date(i.due_date)}
            for i in p.installments
        ],
    }


def is_online(device: Device) -> bool:
    if device.last_seen_at is None or not device.is_active:
        return False
    window = timedelta(minutes=current_app.config["DEVICE_ONLINE_MINUTES"])
    return now() - device.last_seen_at <= window


def device_json(d: Device):
    return {
        "id": d.id,
        "device_code": d.device_code,
        "device_type": d.device_type,
        "mode": d.mode,
        "group": group_ref(d.group),
        "is_active": d.is_active,
        "has_key": d.api_key_hash is not None,
        "last_sync_at": fmt_dt(d.last_sync_at),
        "last_seen_at": fmt_dt(d.last_seen_at),
        "is_online": is_online(d),
        "sync_requested_at": fmt_dt(d.sync_requested_at),
    }


def session_json(s: AttendanceSession, with_records: bool = False):
    present = sum(1 for r in s.records if r.status == "present")
    data = {
        "id": s.id,
        "session_date": fmt_date(s.session_date),
        "started_at": fmt_dt(s.started_at),
        "group": group_ref(s.group),
        "course": course_ref(s.course, with_title=True),
        "lecturer": person_ref(s.lecturer),
        "opened_by_role": s.opened_by_role,
        "lecturer_absent": s.lecturer_absent,
        "is_confirmed": s.is_confirmed,
        "present_count": present,
        "absent_count": sum(1 for r in s.records if r.status == "absent"),
        "manual_marks": sum(1 for r in s.records if r.method == "manual"),
    }
    if with_records:
        records = sorted(s.records, key=lambda r: r.student.full_name)
        data["records"] = [
            {
                "student": student_ref(r.student),
                "status": r.status,
                "method": r.method,
                "marked_at": fmt_dt(r.marked_at),
            }
            for r in records
        ]
    return data


def exam_json(e: Exam):
    # A student scanned twice counts once; eligible if their last scan was.
    last_scans = (
        db.select(ExamScan.student_id, func.max(ExamScan.id).label("last_id"))
        .where(ExamScan.exam_id == e.id)
        .group_by(ExamScan.student_id)
        .subquery()
    )
    scanned, eligible = db.session.execute(
        db.select(
            func.count(),
            func.coalesce(func.sum(case((ExamScan.is_eligible.is_(True), 1), else_=0)), 0),
        ).join(last_scans, ExamScan.id == last_scans.c.last_id)
    ).one()
    return {
        "id": e.id,
        "course": course_ref(e.course, with_title=True),
        "exam_date": fmt_date(e.exam_date),
        "hall": e.hall,
        "device": device_ref(e.device),
        "scanned_count": scanned or 0,
        "eligible_count": eligible or 0,
    }


def exam_scan_json(s: ExamScan):
    return {
        "student": student_ref(s.student),
        "scanned_at": fmt_dt(s.scanned_at),
        "is_eligible": s.is_eligible,
        "reason": s.reason,
        "override_applied": s.override_applied,
    }


def override_json(o: ExamOverride):
    return {
        "id": o.id,
        "exam_id": o.exam_id,
        "student_id": o.student_id,
        "reason": o.reason,
        "approved_by": person_ref(o.approved_by),
        "created_at": fmt_dt(o.created_at),
    }


def alert_json(a: Alert):
    return {
        "id": a.id,
        "alert_type": a.alert_type,
        "student": student_ref(a.student),
        "card_uid": a.card_uid,
        "details": a.details or {},
        "created_at": fmt_dt(a.created_at),
        "reviewed_at": fmt_dt(a.reviewed_at),
    }


def import_json(i: Import):
    return {
        "id": i.id,
        "import_type": i.import_type,
        "file_name": i.file_name,
        "uploaded_by": person_ref(i.uploaded_by),
        "rows_ok": i.rows_ok,
        "rows_rejected": i.rows_rejected,
        "created_at": fmt_dt(i.created_at),
    }


def registration_json(r: CardRegistration):
    return {
        "id": r.id,
        "status": r.status,
        "student_id": r.student_id,
        "device_id": r.device_id,
        "card_uid": r.card_uid,
        "message": r.message,
        "created_at": fmt_dt(r.created_at),
        "expires_at": fmt_dt(r.expires_at),
    }


def dt_or_none(value: datetime | None):
    return fmt_dt(value)
