"""Courses, lecturers, groups, delegates and course assignments (APP-17, APP-19)."""
from flask import jsonify, request
from sqlalchemy import func, or_

from ..errors import BusinessRule, Conflict, ValidationError
from ..extensions import db
from ..models import Card, Course, Group, GroupCourse, Lecturer, Level, Speciality, Student
from ..security import ACADEMIC, SUPER_ADMIN, login_required, roles_required
from ..services.gate import normalize_uid
from ..services.serializers import course_json, group_detail, group_summary, lecturer_json
from ..utils import arg_bool, arg_int, body, get_or_404, paginate_query, req_int, req_str
from . import bp

EDITORS = (SUPER_ADMIN, ACADEMIC)


def _search(q, columns):
    text = (request.args.get("search") or "").strip().lower()
    if text:
        like = f"%{text}%"
        q = q.where(or_(*[func.lower(c).like(like) for c in columns]))
    return q


# ---- Courses ---------------------------------------------------------------------------


@bp.get("/courses")
@login_required
def list_courses():
    q = db.select(Course)
    for field, column in (("level_id", Course.level_id), ("speciality_id", Course.speciality_id),
                          ("semester", Course.semester)):
        value = arg_int(field)
        if value is not None:
            q = q.where(column == value)
    archived = arg_bool("is_archived")
    if archived is not None:
        q = q.where(Course.is_archived.is_(archived))
    q = _search(q, [Course.code, Course.title]).order_by(Course.is_archived, Course.code)
    return jsonify(paginate_query(q, course_json))


def _apply_course(course: Course, data: dict) -> None:
    code = req_str(data, "code", 20).upper()
    taken = db.session.scalar(
        db.select(Course.id).where(func.upper(Course.code) == code, Course.id != (course.id or 0))
    )
    if taken is not None:
        raise Conflict("code already exists", {"code": "already exists"})
    course.code = code
    course.title = req_str(data, "title", 160)
    course.level_id = get_or_404(Level, req_int(data, "level_id"), "Level").id
    course.speciality_id = get_or_404(Speciality, req_int(data, "speciality_id"), "Speciality").id
    course.semester = req_int(data, "semester", required=False, minimum=1) or 1


@bp.post("/courses")
@roles_required(*EDITORS)
def create_course():
    course = Course()
    _apply_course(course, body())
    db.session.add(course)
    db.session.commit()
    return jsonify(course_json(course)), 201


@bp.put("/courses/<int:course_id>")
@roles_required(*EDITORS)
def update_course(course_id):
    course = get_or_404(Course, course_id, "Course")
    _apply_course(course, body())
    db.session.commit()
    return jsonify(course_json(course))


@bp.post("/courses/<int:course_id>/archive")
@roles_required(*EDITORS)
def archive_course(course_id):
    course = get_or_404(Course, course_id, "Course")
    course.is_archived = True
    db.session.commit()
    return jsonify(course_json(course))


# ---- Lecturers ----------------------------------------------------------------------------


@bp.get("/lecturers")
@login_required
def list_lecturers():
    q = db.select(Lecturer)
    archived = arg_bool("is_archived")
    if archived is not None:
        q = q.where(Lecturer.is_archived.is_(archived))
    q = _search(q, [Lecturer.full_name, Lecturer.email, Lecturer.phone])
    return jsonify(paginate_query(q.order_by(Lecturer.is_archived, Lecturer.full_name),
                                  lecturer_json))


def _apply_lecturer(lecturer: Lecturer, data: dict) -> None:
    lecturer.full_name = req_str(data, "full_name", 120)
    lecturer.email = req_str(data, "email", 160, required=False)
    lecturer.phone = req_str(data, "phone", 40, required=False)
    uid = normalize_uid(req_str(data, "card_uid", 32, required=False))
    if uid:
        other = db.session.scalar(
            db.select(Lecturer.id).where(Lecturer.card_uid == uid, Lecturer.id != (lecturer.id or 0))
        )
        student_card = db.session.scalar(db.select(Card.id).where(Card.card_uid == uid))
        if other is not None or student_card is not None:
            raise Conflict("card already in use", {"card_uid": "already in use"})
    lecturer.card_uid = uid


@bp.post("/lecturers")
@roles_required(*EDITORS)
def create_lecturer():
    lecturer = Lecturer()
    _apply_lecturer(lecturer, body())
    db.session.add(lecturer)
    db.session.commit()
    return jsonify(lecturer_json(lecturer)), 201


@bp.put("/lecturers/<int:lecturer_id>")
@roles_required(*EDITORS)
def update_lecturer(lecturer_id):
    lecturer = get_or_404(Lecturer, lecturer_id, "Lecturer")
    _apply_lecturer(lecturer, body())
    db.session.commit()
    return jsonify(lecturer_json(lecturer))


@bp.post("/lecturers/<int:lecturer_id>/archive")
@roles_required(*EDITORS)
def archive_lecturer(lecturer_id):
    lecturer = get_or_404(Lecturer, lecturer_id, "Lecturer")
    lecturer.is_archived = True
    db.session.commit()
    return jsonify(lecturer_json(lecturer))


# ---- Groups ---------------------------------------------------------------------------------


@bp.get("/groups")
@login_required
def list_groups():
    q = db.select(Group)
    year = request.args.get("academic_year")
    if year:
        q = q.where(Group.academic_year == year)
    level_id = arg_int("level_id")
    if level_id is not None:
        q = q.where(Group.level_id == level_id)
    speciality_id = arg_int("speciality_id")
    if speciality_id is not None:
        q = q.where(Group.speciality_id == speciality_id)
    q = _search(q, [Group.name]).order_by(Group.academic_year.desc(), Group.name)
    return jsonify(paginate_query(q, group_summary))


@bp.get("/groups/<int:group_id>")
@login_required
def get_group(group_id):
    return jsonify(group_detail(get_or_404(Group, group_id, "Group")))


def _apply_group(group: Group, data: dict) -> None:
    name = req_str(data, "name", 60)
    year = req_str(data, "academic_year", 9)
    taken = db.session.scalar(
        db.select(Group.id).where(func.lower(Group.name) == name.lower(),
                                  Group.academic_year == year, Group.id != (group.id or 0))
    )
    if taken is not None:
        raise Conflict("A group with this name already exists this year", {"name": "already exists"})
    group.name, group.academic_year = name, year
    group.level_id = get_or_404(Level, req_int(data, "level_id"), "Level").id
    group.speciality_id = get_or_404(Speciality, req_int(data, "speciality_id"), "Speciality").id


@bp.post("/groups")
@roles_required(*EDITORS)
def create_group():
    group = Group()
    _apply_group(group, body())
    db.session.add(group)
    db.session.commit()
    return jsonify(group_detail(group)), 201


@bp.put("/groups/<int:group_id>")
@roles_required(*EDITORS)
def update_group(group_id):
    group = get_or_404(Group, group_id, "Group")
    _apply_group(group, body())
    db.session.commit()
    return jsonify(group_detail(group))


@bp.put("/groups/<int:group_id>/delegates")
@roles_required(*EDITORS)
def set_delegates(group_id):
    group = get_or_404(Group, group_id, "Group")
    data = body()
    delegate_id = req_int(data, "delegate_student_id", required=False)
    assistant_id = req_int(data, "assistant_student_id", required=False)
    if delegate_id is not None and delegate_id == assistant_id:
        raise BusinessRule("Delegate and assistant must be different students")
    for field, sid in (("delegate_student_id", delegate_id), ("assistant_student_id", assistant_id)):
        if sid is not None:
            student = get_or_404(Student, sid, "Student")
            if student.group_id != group.id:
                raise BusinessRule("The student is not in this group", {field: "not in group"})
    group.delegate_student_id, group.assistant_student_id = delegate_id, assistant_id
    db.session.commit()
    return jsonify(group_detail(group))


@bp.put("/groups/<int:group_id>/courses")
@roles_required(*EDITORS)
def set_group_courses(group_id):
    group = get_or_404(Group, group_id, "Group")
    items = body().get("courses")
    if not isinstance(items, list):
        raise ValidationError("courses must be a list", {"courses": "required"})
    seen = set()
    links = []
    for item in items:
        if not isinstance(item, dict):
            raise ValidationError("Invalid course assignment", {"courses": "invalid"})
        course = get_or_404(Course, req_int(item, "course_id"), "Course")
        lecturer_id = req_int(item, "lecturer_id", required=False)
        if lecturer_id is not None:
            get_or_404(Lecturer, lecturer_id, "Lecturer")
        if course.id in seen:
            raise BusinessRule(f"Course {course.code} is listed twice")
        seen.add(course.id)
        links.append(GroupCourse(course_id=course.id, lecturer_id=lecturer_id))
    group.course_links.clear()
    db.session.flush()
    group.course_links.extend(links)
    db.session.commit()
    return jsonify(group_detail(group))
