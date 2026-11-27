"""Gate checks (APP-12), campus presence (APP-13), manual entry limit (APP-29)."""
from __future__ import annotations

from datetime import date, datetime, timedelta

from flask import current_app
from sqlalchemy import func

from ..extensions import db
from ..models import CampusPresence, Card, Device, GateLog, Lecturer, Student
from . import alerts
from .school import FeeCalculator

OK, NOT_OK, UNKNOWN, DISABLED, LIMIT_REACHED = (
    "OK",
    "NOT_OK",
    "UNKNOWN",
    "DISABLED",
    "LIMIT_REACHED",
)


def normalize_uid(uid) -> str | None:
    if uid in (None, ""):
        return None
    return str(uid).strip().upper().replace(":", "").replace(" ", "")


def active_card(student_id: int) -> Card | None:
    return db.session.scalar(
        db.select(Card)
        .where(Card.student_id == student_id, Card.status == "active")
        .order_by(Card.registered_at.desc())
    )


def month_start(d: date) -> datetime:
    return datetime(d.year, d.month, 1)


def manual_entries_counted(student_id: int, on: date) -> int:
    """Manual entries this month that count toward the limit: only accepted
    entries made while the student's current card was already active."""
    card = active_card(student_id)
    if card is None:
        return 0
    since = max(month_start(on), card.registered_at)
    return db.session.scalar(
        db.select(func.count())
        .select_from(GateLog)
        .where(
            GateLog.student_id == student_id,
            GateLog.method == "manual",
            GateLog.counts_toward_limit.is_(True),
            GateLog.scanned_at >= since,
        )
    ) or 0


def _resolve(card_uid: str | None, matricule: str | None):
    """Returns (student, card, signal_if_unresolved)."""
    if card_uid:
        card = db.session.scalar(db.select(Card).where(Card.card_uid == card_uid))
        if card is None:
            return None, None, UNKNOWN
        if card.status != "active":
            return card.student, card, DISABLED
        return card.student, card, None
    student = db.session.scalar(
        db.select(Student).where(func.lower(Student.matricule) == matricule.lower())
    )
    if student is None:
        return None, None, UNKNOWN
    return student, None, None


def gate_check(
    device: Device,
    *,
    card_uid=None,
    matricule=None,
    scanned_at: datetime,
    client_ref: str | None = None,
    calc: FeeCalculator | None = None,
) -> dict:
    """Checks a card or matricule, logs it and returns what the gate shows.

    With a client_ref (offline scans uploaded by sync-up) a repeated upload
    returns the first result and creates nothing new.
    """
    card_uid = normalize_uid(card_uid)
    matricule = (str(matricule).strip() or None) if matricule is not None else None
    if not card_uid and not matricule:
        from ..errors import ValidationError

        raise ValidationError("card_uid or matricule is required", {"card_uid": "required"})

    if client_ref:
        previous = db.session.scalar(
            db.select(GateLog).where(
                GateLog.device_id == device.id, GateLog.client_ref == client_ref
            )
        )
        if previous is not None:
            return {"signal": previous.signal, "duplicate": True, "log_id": previous.id}

    method = "card" if card_uid else "manual"
    student, card, signal = _resolve(card_uid, matricule)
    if student is not None and not student.is_active:
        signal = UNKNOWN
    counts = False
    fees = None
    limit = current_app.config["MANUAL_ENTRY_LIMIT"]
    used = None

    if signal is None:
        if method == "manual":
            used = manual_entries_counted(student.id, scanned_at.date())
            has_card = active_card(student.id) is not None
            if has_card and used >= limit:
                signal = LIMIT_REACHED
                alerts.raise_alert(
                    alerts.MANUAL_ENTRY_LIMIT,
                    student_id=student.id,
                    card_uid=None,
                    details={
                        "month": scanned_at.strftime("%Y-%m"),
                        "manual_entries": used + 1,
                        "limit": limit,
                        "device_code": device.device_code,
                    },
                    dedupe_key=f"mel:{student.id}:{scanned_at:%Y-%m}",
                )
            counts = has_card and signal is None
        if signal is None:
            calc = calc or FeeCalculator(on=scanned_at.date())
            fees = calc.fees(student)
            signal = OK if fees["fee_status"] == "OK" else NOT_OK

    log = GateLog(
        device_id=device.id,
        client_ref=client_ref,
        student_id=student.id if student else None,
        card_uid=card_uid,
        matricule=matricule or (student.matricule if student else None),
        method=method,
        signal=signal,
        counts_toward_limit=counts,
        scanned_at=scanned_at,
    )
    db.session.add(log)
    db.session.flush()

    if signal in (OK, NOT_OK):
        _record_presence(student.id, scanned_at, method, device.id)
    if method == "card" and card is not None and signal in (OK, NOT_OK):
        _check_double_scan(log, device)

    result = {
        "signal": signal,
        "duplicate": False,
        "log_id": log.id,
        "method": method,
        "student": None,
    }
    if student is not None and signal != UNKNOWN:
        result["student"] = {
            "id": student.id,
            "matricule": student.matricule,
            "full_name": student.full_name,
            "photo_url": student.photo_url,
        }
    if fees is not None:
        result.update(
            fee_status=fees["fee_status"],
            amount_paid=fees["amount_paid"],
            amount_left=fees["amount_left"],
            amount_due_now=fees["amount_due_now"],
            amount_overdue=fees["amount_overdue"],
        )
    if method == "manual" and student is not None and signal != UNKNOWN:
        now_used = (used or 0) + (1 if counts else 0)
        result["manual_entries_this_month"] = now_used
        result["manual_entries_left"] = max(0, limit - now_used)
    result["message"] = {
        OK: "Fees OK",
        NOT_OK: "Fees not up to date",
        UNKNOWN: "Unknown card or matricule",
        DISABLED: "Card disabled",
        LIMIT_REACHED: "Manual entry limit reached: see the administration",
    }[signal]
    return result


def _record_presence(student_id: int, at: datetime, method: str, device_id: int) -> None:
    presence = db.session.scalar(
        db.select(CampusPresence).where(
            CampusPresence.student_id == student_id,
            CampusPresence.presence_date == at.date(),
        )
    )
    if presence is None:
        db.session.add(
            CampusPresence(
                student_id=student_id,
                presence_date=at.date(),
                first_seen_at=at,
                method=method,
                device_id=device_id,
            )
        )
    elif at < presence.first_seen_at:
        presence.first_seen_at, presence.method = at, method


def _check_double_scan(log: GateLog, device: Device) -> None:
    window = timedelta(minutes=current_app.config["DOUBLE_SCAN_MINUTES"])
    other = db.session.scalar(
        db.select(GateLog)
        .where(
            GateLog.card_uid == log.card_uid,
            GateLog.method == "card",
            GateLog.id != log.id,
            GateLog.signal.in_([OK, NOT_OK]),
            GateLog.scanned_at >= log.scanned_at - window,
            GateLog.scanned_at <= log.scanned_at + window,
        )
        .order_by(GateLog.scanned_at)
    )
    if other is None:
        return
    first, second = sorted([other, log], key=lambda x: x.scanned_at)
    alerts.raise_alert(
        alerts.DOUBLE_GATE_SCAN,
        student_id=log.student_id,
        card_uid=log.card_uid,
        details={
            "device_code": device.device_code,
            "first_scan": first.scanned_at.isoformat(),
            "second_scan": second.scanned_at.isoformat(),
        },
        dedupe_key=f"dgs:{log.card_uid}:{first.id}",
    )


def campus_days(student_id: int, year: int, month: int) -> list[date]:
    start = date(year, month, 1)
    end = date(year + (month == 12), month % 12 + 1, 1)
    return db.session.scalars(
        db.select(CampusPresence.presence_date)
        .where(
            CampusPresence.student_id == student_id,
            CampusPresence.presence_date >= start,
            CampusPresence.presence_date < end,
        )
        .order_by(CampusPresence.presence_date)
    ).all()


def card_in_use(card_uid: str) -> bool:
    """A uid already given to a student (even disabled) or a lecturer."""
    return (
        db.session.scalar(db.select(Card.id).where(Card.card_uid == card_uid)) is not None
        or db.session.scalar(db.select(Lecturer.id).where(Lecturer.card_uid == card_uid))
        is not None
    )
