"""Database-backed calculations built on services.rules.

Fee status, attendance percentages and eligibility are always calculated on
request from payments and attendance records, never stored (APP-11).
"""
from __future__ import annotations

from collections import defaultdict
from datetime import date

from flask import current_app
from sqlalchemy import func

from ..extensions import db
from ..models import (
    AttendanceRecord,
    AttendanceSession,
    Exam,
    ExamOverride,
    FeePlan,
    Payment,
    Student,
)
from ..utils import academic_year_bounds, academic_year_of, today
from . import rules


class FeeCalculator:
    """Fee status for many students with two queries in total."""

    def __init__(self, on: date | None = None, academic_year: str | None = None):
        self.on = on or today()
        self.year = academic_year or academic_year_of(self.on)
        plans = db.session.scalars(
            db.select(FeePlan).where(FeePlan.academic_year == self.year)
        ).all()
        self._plans = {
            (p.level_id, p.speciality_id): (
                p,
                [rules.Installment(i.number, i.amount, i.due_date) for i in p.installments],
            )
            for p in plans
        }
        self._paid: dict[int, int] | None = None

    def plan_for(self, student: Student):
        return self._plans.get((student.level_id, student.speciality_id))

    def paid(self, student_id: int) -> int:
        if self._paid is None:
            rows = db.session.execute(
                db.select(Payment.student_id, func.sum(Payment.amount))
                .where(Payment.academic_year == self.year)
                .group_by(Payment.student_id)
            ).all()
            self._paid = {sid: int(total or 0) for sid, total in rows}
        return self._paid.get(student_id, 0)

    def fees(self, student: Student) -> dict:
        paid = self.paid(student.id)
        found = self.plan_for(student)
        if found is None:
            # No fee plan configured for this level/speciality/year.
            return {
                "total_amount": 0,
                "amount_paid": paid,
                "amount_left": 0,
                "amount_due_now": 0,
                "amount_overdue": 0,
                "fee_status": None,
                "next_due_date": None,
                "installments": [],
                "academic_year": self.year,
            }
        plan, installments = found
        result = rules.compute_fees(
            plan.total_amount, installments, plan.grace_days, paid, self.on
        )
        result["academic_year"] = self.year
        return result

    def status(self, student: Student) -> str | None:
        return self.fees(student)["fee_status"]

    def due_by(self, student: Student, on: date) -> int:
        found = self.plan_for(student)
        return rules.amount_due_by(found[1], on) if found else 0


# ---- Attendance ----------------------------------------------------------------


def _session_filter(query, frm: date | None, to: date | None):
    query = query.where(AttendanceSession.lecturer_absent.is_(False))
    if frm:
        query = query.where(AttendanceSession.session_date >= frm)
    if to:
        query = query.where(AttendanceSession.session_date <= to)
    return query


def held_counts(
    frm: date | None, to: date | None, group_ids=None, course_id: int | None = None
) -> dict[tuple[int, int], int]:
    """Sessions held per (group_id, course_id)."""
    q = db.select(
        AttendanceSession.group_id, AttendanceSession.course_id, func.count()
    ).group_by(AttendanceSession.group_id, AttendanceSession.course_id)
    q = _session_filter(q, frm, to)
    if group_ids is not None:
        q = q.where(AttendanceSession.group_id.in_(list(group_ids)))
    if course_id:
        q = q.where(AttendanceSession.course_id == course_id)
    return {(g, c): n for g, c, n in db.session.execute(q).all()}


def present_counts(
    frm: date | None, to: date | None, student_ids=None, course_id: int | None = None
) -> dict[tuple[int, int, int], int]:
    """Sessions present per (student_id, group_id, course_id)."""
    q = (
        db.select(
            AttendanceRecord.student_id,
            AttendanceSession.group_id,
            AttendanceSession.course_id,
            func.count(),
        )
        .join(AttendanceSession, AttendanceRecord.session_id == AttendanceSession.id)
        .where(AttendanceRecord.status == "present")
        .group_by(
            AttendanceRecord.student_id,
            AttendanceSession.group_id,
            AttendanceSession.course_id,
        )
    )
    q = _session_filter(q, frm, to)
    if student_ids is not None:
        q = q.where(AttendanceRecord.student_id.in_(list(student_ids)))
    if course_id:
        q = q.where(AttendanceSession.course_id == course_id)
    return {(s, g, c): n for s, g, c, n in db.session.execute(q).all()}


def year_bounds_today() -> tuple[date, date]:
    return academic_year_bounds(academic_year_of(today()))


def course_attendance(student: Student) -> list[dict]:
    """Per course of the student's group, for the current academic year."""
    if student.group_id is None:
        return []
    frm, to = year_bounds_today()
    held = held_counts(frm, to, [student.group_id])
    present = present_counts(frm, to, [student.id])
    from .serializers import course_ref
    from ..models import Course

    rows = []
    for (group_id, course_id), n_held in held.items():
        n_present = present.get((student.id, group_id, course_id), 0)
        course = db.session.get(Course, course_id)
        rows.append(
            {
                "course": course_ref(course, with_title=True),
                "sessions_present": n_present,
                "sessions_held": n_held,
                "attendance_pct": rules.attendance_pct(n_present, n_held),
            }
        )
    rows.sort(key=lambda r: r["course"]["code"])
    return rows


def course_stats(student: Student, course_id: int) -> tuple[int, int]:
    """(present, held) for one course in the student's current group."""
    if student.group_id is None:
        return 0, 0
    frm, to = year_bounds_today()
    held = held_counts(frm, to, [student.group_id], course_id).get(
        (student.group_id, course_id), 0
    )
    present = present_counts(frm, to, [student.id], course_id).get(
        (student.id, student.group_id, course_id), 0
    )
    return present, held


# ---- Exam eligibility ------------------------------------------------------------


def eligibility_for(student: Student, exam: Exam, calc: FeeCalculator | None = None) -> dict:
    calc = calc or FeeCalculator(academic_year=academic_year_of(exam.exam_date))
    present, held = course_stats(student, exam.course_id)
    override = db.session.scalar(
        db.select(ExamOverride).where(
            ExamOverride.exam_id == exam.id, ExamOverride.student_id == student.id
        )
    )
    result = rules.eligibility(
        amount_paid=calc.paid(student.id),
        due_by_exam=calc.due_by(student, exam.exam_date),
        sessions_present=present,
        sessions_held=held,
        min_pct=current_app.config["ATTENDANCE_MIN_PCT"],
        has_override=override is not None,
    )
    from .serializers import course_ref, override_json

    return {
        "exam_id": exam.id,
        "course": course_ref(exam.course),
        "exam_date": exam.exam_date.isoformat(),
        **result,
        "override": override_json(override) if override else None,
    }


def group_students(group_id: int) -> list[Student]:
    return db.session.scalars(
        db.select(Student)
        .where(Student.group_id == group_id, Student.is_active.is_(True))
        .order_by(Student.full_name)
    ).all()


def counts_by(rows) -> dict:
    out: dict = defaultdict(int)
    for key in rows:
        out[key] += 1
    return out
