from flask import jsonify, request
from sqlalchemy import func, or_

from ..errors import BusinessRule, Conflict, ValidationError
from ..extensions import db
from ..models import Card, Exam, Group, GroupCourse, Level, Payment, Speciality, Student
from ..security import FINANCE, SUPER_ADMIN, login_required, roles_required
from ..services import gate
from ..services.school import FeeCalculator, course_attendance, eligibility_for
from ..services.serializers import (
    card_json,
    payment_json,
    speciality_ref,
    student_summary,
)
from ..utils import (
    academic_year_of,
    arg_int,
    body,
    get_or_404,
    paginate_list,
    paginate_query,
    req_int,
    req_str,
    today,
)
from . import bp


def student_detail(student: Student, calc: FeeCalculator | None = None) -> dict:
    calc = calc or FeeCalculator()
    card = gate.active_card(student.id)
    t = today()
    return {
        **student_summary(student, calc),
        "speciality": speciality_ref(student.speciality, with_name=True),
        "is_active": student.is_active,
        "fees": calc.fees(student),
        "active_card": card_json(card),
        "manual_entries_this_month": gate.manual_entries_counted(student.id, t),
        "campus_days_this_month": len(gate.campus_days(student.id, t.year, t.month)),
    }


@bp.get("/students")
@login_required
def list_students():
    q = db.select(Student)
    search = (request.args.get("search") or "").strip()
    if search:
        like = f"%{search.lower()}%"
        q = q.where(or_(func.lower(Student.full_name).like(like),
                        func.lower(Student.matricule).like(like)))
    for field, column in (("level_id", Student.level_id),
                          ("speciality_id", Student.speciality_id),
                          ("group_id", Student.group_id)):
        value = arg_int(field)
        if value is not None:
            q = q.where(column == value)
    if request.args.get("is_active") is not None:
        q = q.where(Student.is_active.is_(request.args["is_active"].lower() == "true"))
    q = q.order_by(Student.full_name, Student.id)

    calc = FeeCalculator()
    fee_status = request.args.get("fee_status")
    if fee_status:
        if fee_status not in ("OK", "NOT_OK"):
            raise ValidationError("fee_status must be OK or NOT_OK", {"fee_status": "invalid"})
        # Calculated on request, so the filter runs after loading.
        rows = [student_summary(s, calc) for s in db.session.scalars(q)]
        return jsonify(paginate_list([r for r in rows if r["fee_status"] == fee_status]))
    return jsonify(paginate_query(q, lambda s: student_summary(s, calc)))


@bp.get("/students/<int:student_id>")
@login_required
def get_student(student_id):
    return jsonify(student_detail(get_or_404(Student, student_id, "Student")))


def _apply_input(student: Student, data: dict) -> None:
    matricule = req_str(data, "matricule", 40)
    full_name = req_str(data, "full_name", 160)
    level_id = req_int(data, "level_id")
    speciality_id = req_int(data, "speciality_id")
    group_id = req_int(data, "group_id", required=False)
    taken = db.session.scalar(
        db.select(Student.id).where(func.lower(Student.matricule) == matricule.lower(),
                                    Student.id != (student.id or 0))
    )
    if taken is not None:
        raise Conflict("Matricule already exists", {"matricule": "already exists"})
    get_or_404(Level, level_id, "Level")
    get_or_404(Speciality, speciality_id, "Speciality")
    if group_id is not None:
        group = get_or_404(Group, group_id, "Group")
        if group.level_id != level_id or group.speciality_id != speciality_id:
            raise BusinessRule("The group does not match the level and speciality",
                               {"group_id": "does not match level/speciality"})
    student.matricule, student.full_name = matricule, full_name
    student.level_id, student.speciality_id, student.group_id = level_id, speciality_id, group_id
    if "is_active" in data:
        student.is_active = bool(data["is_active"])


@bp.post("/students")
@roles_required(SUPER_ADMIN)
def create_student():
    student = Student()
    _apply_input(student, body())
    db.session.add(student)
    db.session.commit()
    return jsonify(student_detail(student)), 201


@bp.put("/students/<int:student_id>")
@roles_required(SUPER_ADMIN)
def update_student(student_id):
    student = get_or_404(Student, student_id, "Student")
    _apply_input(student, body())
    db.session.commit()
    return jsonify(student_detail(student))


@bp.get("/students/<int:student_id>/payments")
@roles_required(SUPER_ADMIN, FINANCE)
def student_payments(student_id):
    get_or_404(Student, student_id, "Student")
    q = (db.select(Payment).where(Payment.student_id == student_id)
         .order_by(Payment.payment_date.desc(), Payment.id.desc()))
    return jsonify(paginate_query(q, payment_json))


@bp.get("/students/<int:student_id>/attendance")
@login_required
def student_attendance(student_id):
    return jsonify(course_attendance(get_or_404(Student, student_id, "Student")))


@bp.get("/students/<int:student_id>/campus-days")
@login_required
def student_campus_days(student_id):
    get_or_404(Student, student_id, "Student")
    month = request.args.get("month") or today().strftime("%Y-%m")
    try:
        year, mon = (int(x) for x in month.split("-"))
        if not 1 <= mon <= 12:
            raise ValueError
    except ValueError:
        raise ValidationError("month must be YYYY-MM", {"month": "invalid"}) from None
    days = gate.campus_days(student_id, year, mon)
    return jsonify(month=f"{year:04d}-{mon:02d}", days=[d.isoformat() for d in days],
                   count=len(days))


@bp.get("/students/<int:student_id>/cards")
@login_required
def student_cards(student_id):
    get_or_404(Student, student_id, "Student")
    cards = db.session.scalars(
        db.select(Card).where(Card.student_id == student_id).order_by(Card.registered_at.desc())
    ).all()
    return jsonify([card_json(c) for c in cards])


@bp.get("/students/<int:student_id>/exam-eligibility")
@login_required
def student_exam_eligibility(student_id):
    student = get_or_404(Student, student_id, "Student")
    if student.group_id is None:
        return jsonify([])
    course_ids = db.session.scalars(
        db.select(GroupCourse.course_id).where(GroupCourse.group_id == student.group_id)
    ).all()
    year = academic_year_of(today())
    exams = db.session.scalars(
        db.select(Exam).where(Exam.course_id.in_(course_ids)).order_by(Exam.exam_date.desc())
    ).all()
    calcs: dict[str, FeeCalculator] = {}
    out = []
    for exam in exams:
        exam_year = academic_year_of(exam.exam_date)
        if exam_year != year:
            continue
        calc = calcs.setdefault(exam_year, FeeCalculator(academic_year=exam_year))
        out.append(eligibility_for(student, exam, calc))
    return jsonify(out)
