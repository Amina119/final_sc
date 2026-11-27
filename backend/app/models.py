"""Database schema (APP-02). Works on SQLite (dev) and MySQL/PostgreSQL.

Datetimes are naive local times of the school (see utils.now()).
"""
from __future__ import annotations

from datetime import date, datetime

from sqlalchemy import JSON, ForeignKey, Index, String, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column, relationship

from .extensions import db

ROLES = ("super_admin", "finance", "academic")
DEVICE_TYPES = ("gate", "attendance", "admin")


def _now() -> datetime:
    from .utils import now

    return now()


DEVICE_MODES = {
    "gate": ("gate",),
    "attendance": ("attendance", "exam"),
    "admin": ("registration", "exam"),
}


class AdminUser(db.Model):
    __tablename__ = "admin_users"
    id: Mapped[int] = mapped_column(primary_key=True)
    full_name: Mapped[str] = mapped_column(String(120))
    email: Mapped[str] = mapped_column(String(160), unique=True)
    password_hash: Mapped[str] = mapped_column(String(255))
    role: Mapped[str] = mapped_column(String(20))
    is_active: Mapped[bool] = mapped_column(default=True)
    created_at: Mapped[datetime] = mapped_column(default=_now)


class RevokedToken(db.Model):
    """JWT ids invalidated by logout."""

    __tablename__ = "revoked_tokens"
    jti: Mapped[str] = mapped_column(String(64), primary_key=True)
    expires_at: Mapped[datetime]


class Level(db.Model):
    __tablename__ = "levels"
    id: Mapped[int] = mapped_column(primary_key=True)
    name: Mapped[str] = mapped_column(String(60), unique=True)


class Speciality(db.Model):
    __tablename__ = "specialities"
    id: Mapped[int] = mapped_column(primary_key=True)
    code: Mapped[str] = mapped_column(String(20), unique=True)
    name: Mapped[str] = mapped_column(String(120))


class Lecturer(db.Model):
    __tablename__ = "lecturers"
    id: Mapped[int] = mapped_column(primary_key=True)
    full_name: Mapped[str] = mapped_column(String(120))
    email: Mapped[str | None] = mapped_column(String(160))
    phone: Mapped[str | None] = mapped_column(String(40))
    card_uid: Mapped[str | None] = mapped_column(String(32), unique=True)
    is_archived: Mapped[bool] = mapped_column(default=False)


class Course(db.Model):
    __tablename__ = "courses"
    id: Mapped[int] = mapped_column(primary_key=True)
    code: Mapped[str] = mapped_column(String(20), unique=True)
    title: Mapped[str] = mapped_column(String(160))
    level_id: Mapped[int] = mapped_column(ForeignKey("levels.id"))
    speciality_id: Mapped[int] = mapped_column(ForeignKey("specialities.id"))
    semester: Mapped[int] = mapped_column(default=1)
    is_archived: Mapped[bool] = mapped_column(default=False)

    level: Mapped[Level] = relationship()
    speciality: Mapped[Speciality] = relationship()


class Group(db.Model):
    # "groups" is a reserved word in MySQL 8.
    __tablename__ = "class_groups"
    __table_args__ = (UniqueConstraint("name", "academic_year"),)
    id: Mapped[int] = mapped_column(primary_key=True)
    name: Mapped[str] = mapped_column(String(60))
    academic_year: Mapped[str] = mapped_column(String(9))
    level_id: Mapped[int] = mapped_column(ForeignKey("levels.id"))
    speciality_id: Mapped[int] = mapped_column(ForeignKey("specialities.id"))
    delegate_student_id: Mapped[int | None] = mapped_column(
        ForeignKey("students.id", use_alter=True, name="fk_group_delegate")
    )
    assistant_student_id: Mapped[int | None] = mapped_column(
        ForeignKey("students.id", use_alter=True, name="fk_group_assistant")
    )

    level: Mapped[Level] = relationship()
    speciality: Mapped[Speciality] = relationship()
    delegate: Mapped[Student | None] = relationship(foreign_keys=[delegate_student_id])
    assistant: Mapped[Student | None] = relationship(foreign_keys=[assistant_student_id])
    course_links: Mapped[list[GroupCourse]] = relationship(
        back_populates="group", cascade="all, delete-orphan"
    )


class GroupCourse(db.Model):
    """Which lecturer teaches which course to a group."""

    __tablename__ = "group_courses"
    group_id: Mapped[int] = mapped_column(ForeignKey("class_groups.id"), primary_key=True)
    course_id: Mapped[int] = mapped_column(ForeignKey("courses.id"), primary_key=True)
    lecturer_id: Mapped[int | None] = mapped_column(ForeignKey("lecturers.id"))

    group: Mapped[Group] = relationship(back_populates="course_links")
    course: Mapped[Course] = relationship()
    lecturer: Mapped[Lecturer | None] = relationship()


class Student(db.Model):
    __tablename__ = "students"
    id: Mapped[int] = mapped_column(primary_key=True)
    matricule: Mapped[str] = mapped_column(String(40), unique=True)
    full_name: Mapped[str] = mapped_column(String(160))
    level_id: Mapped[int] = mapped_column(ForeignKey("levels.id"))
    speciality_id: Mapped[int] = mapped_column(ForeignKey("specialities.id"))
    group_id: Mapped[int | None] = mapped_column(ForeignKey("class_groups.id"), index=True)
    photo_url: Mapped[str | None] = mapped_column(String(255))
    is_active: Mapped[bool] = mapped_column(default=True)
    created_at: Mapped[datetime] = mapped_column(default=_now)

    level: Mapped[Level] = relationship()
    speciality: Mapped[Speciality] = relationship()
    group: Mapped[Group | None] = relationship(foreign_keys=[group_id])


class Card(db.Model):
    """RFID card. A uid is never reused, even after being disabled."""

    __tablename__ = "cards"
    id: Mapped[int] = mapped_column(primary_key=True)
    student_id: Mapped[int] = mapped_column(ForeignKey("students.id"), index=True)
    card_uid: Mapped[str] = mapped_column(String(32), unique=True)
    status: Mapped[str] = mapped_column(String(10), default="active")  # active|disabled
    registered_at: Mapped[datetime] = mapped_column(default=_now)
    disabled_at: Mapped[datetime | None]
    disabled_reason: Mapped[str | None] = mapped_column(String(255))

    student: Mapped[Student] = relationship()


class FeePlan(db.Model):
    __tablename__ = "fee_plans"
    __table_args__ = (UniqueConstraint("academic_year", "level_id", "speciality_id"),)
    id: Mapped[int] = mapped_column(primary_key=True)
    academic_year: Mapped[str] = mapped_column(String(9))
    level_id: Mapped[int] = mapped_column(ForeignKey("levels.id"))
    speciality_id: Mapped[int] = mapped_column(ForeignKey("specialities.id"))
    total_amount: Mapped[int]
    grace_days: Mapped[int] = mapped_column(default=0)

    level: Mapped[Level] = relationship()
    speciality: Mapped[Speciality] = relationship()
    installments: Mapped[list[FeeInstallment]] = relationship(
        back_populates="plan",
        cascade="all, delete-orphan",
        order_by="FeeInstallment.number",
    )


class FeeInstallment(db.Model):
    __tablename__ = "fee_installments"
    id: Mapped[int] = mapped_column(primary_key=True)
    fee_plan_id: Mapped[int] = mapped_column(ForeignKey("fee_plans.id"), index=True)
    number: Mapped[int]
    amount: Mapped[int]
    due_date: Mapped[date]

    plan: Mapped[FeePlan] = relationship(back_populates="installments")


class Import(db.Model):
    __tablename__ = "imports"
    id: Mapped[int] = mapped_column(primary_key=True)
    import_type: Mapped[str] = mapped_column(String(10))  # students|payments
    file_name: Mapped[str] = mapped_column(String(255))
    uploaded_by_id: Mapped[int] = mapped_column(ForeignKey("admin_users.id"))
    rows_ok: Mapped[int] = mapped_column(default=0)
    rows_rejected: Mapped[int] = mapped_column(default=0)
    created_at: Mapped[datetime] = mapped_column(default=_now)

    uploaded_by: Mapped[AdminUser] = relationship()


class ImportPreview(db.Model):
    """Validated upload waiting for confirm/cancel (kept in DB so it works
    with several server workers)."""

    __tablename__ = "import_previews"
    id: Mapped[str] = mapped_column(String(32), primary_key=True)
    import_type: Mapped[str] = mapped_column(String(10))
    file_name: Mapped[str] = mapped_column(String(255))
    rows: Mapped[list] = mapped_column(JSON)
    created_by_id: Mapped[int] = mapped_column(ForeignKey("admin_users.id"))
    expires_at: Mapped[datetime]


class Payment(db.Model):
    """One row per payment, never overwritten (audit trail)."""

    __tablename__ = "payments"
    id: Mapped[int] = mapped_column(primary_key=True)
    student_id: Mapped[int] = mapped_column(ForeignKey("students.id"), index=True)
    amount: Mapped[int]
    payment_date: Mapped[date]
    academic_year: Mapped[str] = mapped_column(String(9), index=True)
    receipt_no: Mapped[str] = mapped_column(String(60), unique=True)
    import_id: Mapped[int | None] = mapped_column(ForeignKey("imports.id"))
    created_at: Mapped[datetime] = mapped_column(default=_now)


class Device(db.Model):
    __tablename__ = "devices"
    id: Mapped[int] = mapped_column(primary_key=True)
    device_code: Mapped[str] = mapped_column(String(40), unique=True)
    device_type: Mapped[str] = mapped_column(String(12))
    mode: Mapped[str] = mapped_column(String(12))
    group_id: Mapped[int | None] = mapped_column(ForeignKey("class_groups.id"))
    is_active: Mapped[bool] = mapped_column(default=True)
    # sha256 of the key; the clear key is shown to the admin only once.
    api_key_hash: Mapped[str | None] = mapped_column(String(64), unique=True)
    last_seen_at: Mapped[datetime | None]
    last_sync_at: Mapped[datetime | None]
    sync_requested_at: Mapped[datetime | None]
    created_at: Mapped[datetime] = mapped_column(default=_now)

    group: Mapped[Group | None] = relationship()


class GateLog(db.Model):
    """Every gate check: card scans and manual matricule entries (APP-13)."""

    __tablename__ = "gate_logs"
    __table_args__ = (
        UniqueConstraint("device_id", "client_ref"),
        Index("ix_gate_logs_student_time", "student_id", "scanned_at"),
        Index("ix_gate_logs_card_time", "card_uid", "scanned_at"),
    )
    id: Mapped[int] = mapped_column(primary_key=True)
    device_id: Mapped[int] = mapped_column(ForeignKey("devices.id"))
    client_ref: Mapped[str | None] = mapped_column(String(64))
    student_id: Mapped[int | None] = mapped_column(ForeignKey("students.id"))
    card_uid: Mapped[str | None] = mapped_column(String(32))
    matricule: Mapped[str | None] = mapped_column(String(40))
    method: Mapped[str] = mapped_column(String(10))  # card|manual
    signal: Mapped[str] = mapped_column(String(16))
    counts_toward_limit: Mapped[bool] = mapped_column(default=False)
    scanned_at: Mapped[datetime]

    device: Mapped[Device] = relationship()


class CampusPresence(db.Model):
    """One presence per student per day."""

    __tablename__ = "campus_presences"
    __table_args__ = (UniqueConstraint("student_id", "presence_date"),)
    id: Mapped[int] = mapped_column(primary_key=True)
    student_id: Mapped[int] = mapped_column(ForeignKey("students.id"))
    presence_date: Mapped[date] = mapped_column(index=True)
    first_seen_at: Mapped[datetime]
    method: Mapped[str] = mapped_column(String(10))
    device_id: Mapped[int | None] = mapped_column(ForeignKey("devices.id"))


class AttendanceSession(db.Model):
    __tablename__ = "attendance_sessions"
    __table_args__ = (
        UniqueConstraint("device_id", "client_ref"),
        Index("ix_sessions_group_course", "group_id", "course_id"),
    )
    id: Mapped[int] = mapped_column(primary_key=True)
    device_id: Mapped[int | None] = mapped_column(ForeignKey("devices.id"))
    client_ref: Mapped[str | None] = mapped_column(String(64))
    session_date: Mapped[date] = mapped_column(index=True)
    started_at: Mapped[datetime | None]
    group_id: Mapped[int] = mapped_column(ForeignKey("class_groups.id"))
    course_id: Mapped[int] = mapped_column(ForeignKey("courses.id"))
    lecturer_id: Mapped[int | None] = mapped_column(ForeignKey("lecturers.id"))
    opened_by_role: Mapped[str | None] = mapped_column(String(12))  # delegate|assistant|lecturer
    opened_by_student_id: Mapped[int | None] = mapped_column(ForeignKey("students.id"))
    lecturer_absent: Mapped[bool] = mapped_column(default=False)
    is_confirmed: Mapped[bool] = mapped_column(default=False)
    created_at: Mapped[datetime] = mapped_column(default=_now)

    group: Mapped[Group] = relationship()
    course: Mapped[Course] = relationship()
    lecturer: Mapped[Lecturer | None] = relationship()
    records: Mapped[list[AttendanceRecord]] = relationship(
        back_populates="session", cascade="all, delete-orphan"
    )


class AttendanceRecord(db.Model):
    __tablename__ = "attendance_records"
    __table_args__ = (UniqueConstraint("session_id", "student_id"),)
    id: Mapped[int] = mapped_column(primary_key=True)
    session_id: Mapped[int] = mapped_column(ForeignKey("attendance_sessions.id"))
    student_id: Mapped[int] = mapped_column(ForeignKey("students.id"), index=True)
    status: Mapped[str] = mapped_column(String(8))  # present|absent
    method: Mapped[str | None] = mapped_column(String(8))  # card|manual
    marked_at: Mapped[datetime | None]

    session: Mapped[AttendanceSession] = relationship(back_populates="records")
    student: Mapped[Student] = relationship()


class Exam(db.Model):
    __tablename__ = "exams"
    id: Mapped[int] = mapped_column(primary_key=True)
    course_id: Mapped[int] = mapped_column(ForeignKey("courses.id"))
    exam_date: Mapped[date] = mapped_column(index=True)
    hall: Mapped[str] = mapped_column(String(80))
    device_id: Mapped[int | None] = mapped_column(ForeignKey("devices.id"))
    created_by_id: Mapped[int | None] = mapped_column(ForeignKey("admin_users.id"))
    created_at: Mapped[datetime] = mapped_column(default=_now)

    course: Mapped[Course] = relationship()
    device: Mapped[Device | None] = relationship()


class ExamScan(db.Model):
    """Each exam scan with the eligibility result at scan time (APP-36)."""

    __tablename__ = "exam_scans"
    __table_args__ = (UniqueConstraint("device_id", "client_ref"),)
    id: Mapped[int] = mapped_column(primary_key=True)
    exam_id: Mapped[int] = mapped_column(ForeignKey("exams.id"), index=True)
    student_id: Mapped[int] = mapped_column(ForeignKey("students.id"))
    device_id: Mapped[int | None] = mapped_column(ForeignKey("devices.id"))
    client_ref: Mapped[str | None] = mapped_column(String(64))
    scanned_at: Mapped[datetime]
    is_eligible: Mapped[bool]
    reason: Mapped[str | None] = mapped_column(String(255))
    override_applied: Mapped[bool] = mapped_column(default=False)

    student: Mapped[Student] = relationship()


class ExamOverride(db.Model):
    __tablename__ = "exam_overrides"
    __table_args__ = (UniqueConstraint("exam_id", "student_id"),)
    id: Mapped[int] = mapped_column(primary_key=True)
    exam_id: Mapped[int] = mapped_column(ForeignKey("exams.id"))
    student_id: Mapped[int] = mapped_column(ForeignKey("students.id"))
    reason: Mapped[str] = mapped_column(String(255))
    approved_by_id: Mapped[int] = mapped_column(ForeignKey("admin_users.id"))
    created_at: Mapped[datetime] = mapped_column(default=_now)

    approved_by: Mapped[AdminUser] = relationship()


class Alert(db.Model):
    __tablename__ = "alerts"
    id: Mapped[int] = mapped_column(primary_key=True)
    alert_type: Mapped[str] = mapped_column(String(30), index=True)
    student_id: Mapped[int | None] = mapped_column(ForeignKey("students.id"))
    card_uid: Mapped[str | None] = mapped_column(String(32))
    details: Mapped[dict] = mapped_column(JSON, default=dict)
    # Prevents the same incident from raising several alerts.
    dedupe_key: Mapped[str | None] = mapped_column(String(120), unique=True)
    created_at: Mapped[datetime] = mapped_column(default=_now)
    reviewed_at: Mapped[datetime | None]
    reviewed_by_id: Mapped[int | None] = mapped_column(ForeignKey("admin_users.id"))

    student: Mapped[Student | None] = relationship()


class CardRegistration(db.Model):
    """Admin picks a student, the admin device sends the tapped card (APP-30)."""

    __tablename__ = "card_registrations"
    id: Mapped[int] = mapped_column(primary_key=True)
    student_id: Mapped[int] = mapped_column(ForeignKey("students.id"))
    device_id: Mapped[int] = mapped_column(ForeignKey("devices.id"))
    status: Mapped[str] = mapped_column(String(10), default="pending")
    card_uid: Mapped[str | None] = mapped_column(String(32))
    message: Mapped[str | None] = mapped_column(String(255))
    created_by_id: Mapped[int] = mapped_column(ForeignKey("admin_users.id"))
    created_at: Mapped[datetime] = mapped_column(default=_now)
    expires_at: Mapped[datetime]

    student: Mapped[Student] = relationship()
