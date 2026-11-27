"""Dashboard of the day (APP-16)."""
from datetime import datetime

from flask import jsonify
from sqlalchemy import func

from ..extensions import db
from ..models import Alert, AttendanceSession, CampusPresence, Device, GateLog, Student
from ..security import login_required
from ..services.school import FeeCalculator
from ..services.serializers import is_online
from ..utils import fmt_dt, today
from . import bp


def _count(q) -> int:
    return db.session.scalar(q) or 0


@bp.get("/dashboard")
@login_required
def dashboard():
    t = today()
    calc = FeeCalculator(on=t)
    students = db.session.scalars(db.select(Student).where(Student.is_active.is_(True))).all()
    statuses = [calc.status(s) for s in students]
    day_start = datetime(t.year, t.month, t.day)
    devices = db.session.scalars(db.select(Device).order_by(Device.device_type, Device.device_code))
    return jsonify(
        date=t.isoformat(),
        students_total=len(students),
        students_ok=statuses.count("OK"),
        students_not_ok=statuses.count("NOT_OK"),
        students_no_plan=statuses.count(None),
        campus_entries_today=_count(
            db.select(func.count()).select_from(CampusPresence)
            .where(CampusPresence.presence_date == t)
        ),
        manual_entries_today=_count(
            db.select(func.count()).select_from(GateLog)
            .where(GateLog.method == "manual", GateLog.scanned_at >= day_start,
                   GateLog.signal.in_(["OK", "NOT_OK"]))
        ),
        attendance_sessions_today=_count(
            db.select(func.count()).select_from(AttendanceSession)
            .where(AttendanceSession.session_date == t)
        ),
        open_alerts=_count(
            db.select(func.count()).select_from(Alert).where(Alert.reviewed_at.is_(None))
        ),
        devices=[
            {
                "id": d.id,
                "device_code": d.device_code,
                "device_type": d.device_type,
                "last_sync_at": fmt_dt(d.last_sync_at),
                "is_online": is_online(d),
            }
            for d in devices
            if d.is_active
        ],
    )
