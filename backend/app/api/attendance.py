"""Attendance pages (APP-25)."""
from flask import jsonify
from sqlalchemy.orm import selectinload

from ..extensions import db
from ..models import AttendanceRecord, AttendanceSession
from ..security import ACADEMIC, SUPER_ADMIN, roles_required
from ..services.serializers import session_json
from ..utils import arg_bool, arg_date, arg_int, get_or_404, paginate_query
from . import bp


def _sessions_query(lecturer_absent=None):
    q = db.select(AttendanceSession).options(selectinload(AttendanceSession.records))
    for field, column in (("group_id", AttendanceSession.group_id),
                          ("course_id", AttendanceSession.course_id),
                          ("lecturer_id", AttendanceSession.lecturer_id)):
        value = arg_int(field)
        if value is not None:
            q = q.where(column == value)
    frm, to = arg_date("from"), arg_date("to")
    if frm:
        q = q.where(AttendanceSession.session_date >= frm)
    if to:
        q = q.where(AttendanceSession.session_date <= to)
    if lecturer_absent is None:
        lecturer_absent = arg_bool("lecturer_absent")
    if lecturer_absent is not None:
        q = q.where(AttendanceSession.lecturer_absent.is_(lecturer_absent))
    return q.order_by(AttendanceSession.session_date.desc(), AttendanceSession.started_at.desc(),
                      AttendanceSession.id.desc())


@bp.get("/attendance/sessions")
@roles_required(SUPER_ADMIN, ACADEMIC)
def list_sessions():
    return jsonify(paginate_query(_sessions_query(), session_json))


@bp.get("/attendance/sessions/<int:session_id>")
@roles_required(SUPER_ADMIN, ACADEMIC)
def get_session(session_id):
    session = get_or_404(AttendanceSession, session_id, "Session")
    return jsonify(session_json(session, with_records=True))


@bp.get("/attendance/lecturer-absences")
@roles_required(SUPER_ADMIN, ACADEMIC)
def lecturer_absences():
    return jsonify(paginate_query(_sessions_query(lecturer_absent=True), session_json))
