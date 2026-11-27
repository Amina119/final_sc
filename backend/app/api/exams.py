"""Exams, scans, overrides and exam-morning sync (APP-32..36)."""
from flask import jsonify

from ..errors import BusinessRule, Conflict
from ..extensions import db
from ..models import Course, Device, Exam, ExamOverride, ExamScan, Student
from ..security import ACADEMIC, FINANCE, SUPER_ADMIN, current_user, login_required, roles_required
from ..services.serializers import exam_json, exam_scan_json, override_json
from ..utils import arg_date, arg_int, body, fmt_dt, get_or_404, now, paginate_query, parse_date, req_int, req_str
from . import bp


@bp.get("/exams")
@login_required
def list_exams():
    q = db.select(Exam)
    course_id = arg_int("course_id")
    if course_id is not None:
        q = q.where(Exam.course_id == course_id)
    frm, to = arg_date("from"), arg_date("to")
    if frm:
        q = q.where(Exam.exam_date >= frm)
    if to:
        q = q.where(Exam.exam_date <= to)
    return jsonify(paginate_query(q.order_by(Exam.exam_date.desc(), Exam.id.desc()), exam_json))


@bp.get("/exams/<int:exam_id>")
@login_required
def get_exam(exam_id):
    return jsonify(exam_json(get_or_404(Exam, exam_id, "Exam")))


@bp.post("/exams")
@roles_required(SUPER_ADMIN, ACADEMIC)
def create_exam():
    data = body()
    course = get_or_404(Course, req_int(data, "course_id"), "Course")
    if course.is_archived:
        raise BusinessRule("This course is archived")
    device_id = req_int(data, "device_id", required=False)
    device = None
    if device_id is not None:
        device = get_or_404(Device, device_id, "Device")
        if device.device_type not in ("attendance", "admin"):
            raise BusinessRule("Exams use attendance or admin devices", {"device_id": "invalid type"})
    exam = Exam(
        course_id=course.id,
        exam_date=parse_date(data.get("exam_date"), "exam_date"),
        hall=req_str(data, "hall", 80),
        device_id=device_id,
        created_by_id=current_user().id,
    )
    db.session.add(exam)
    if device is not None:
        # The device downloads the exam and its candidates on its next sync.
        device.sync_requested_at = now()
    db.session.commit()
    return jsonify(exam_json(exam)), 201


@bp.get("/exams/<int:exam_id>/scans")
@login_required
def exam_scans(exam_id):
    get_or_404(Exam, exam_id, "Exam")
    q = (db.select(ExamScan).where(ExamScan.exam_id == exam_id)
         .order_by(ExamScan.scanned_at.desc(), ExamScan.id.desc()))
    return jsonify(paginate_query(q, exam_scan_json, default_per_page=50))


@bp.post("/exams/<int:exam_id>/overrides")
@roles_required(SUPER_ADMIN, FINANCE)
def create_override(exam_id):
    exam = get_or_404(Exam, exam_id, "Exam")
    data = body()
    student = get_or_404(Student, req_int(data, "student_id"), "Student")
    reason = req_str(data, "reason", 255)
    exists = db.session.scalar(
        db.select(ExamOverride).where(ExamOverride.exam_id == exam.id,
                                      ExamOverride.student_id == student.id)
    )
    if exists is not None:
        raise Conflict("This student already has an override for this exam")
    override = ExamOverride(exam_id=exam.id, student_id=student.id, reason=reason,
                            approved_by_id=current_user().id)
    db.session.add(override)
    if exam.device is not None:
        exam.device.sync_requested_at = now()
    db.session.commit()
    return jsonify(override_json(override)), 201


@bp.post("/exams/<int:exam_id>/sync")
@login_required
def sync_exam(exam_id):
    exam = get_or_404(Exam, exam_id, "Exam")
    if exam.device is None:
        raise BusinessRule("No device is assigned to this exam")
    stamp = now()
    exam.device.sync_requested_at = stamp
    db.session.commit()
    return jsonify(requested=1, requested_at=fmt_dt(stamp), device_ids=[exam.device.id])
