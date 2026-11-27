"""Alerts for card lending and keypad abuse (APP-37)."""
from __future__ import annotations

from ..extensions import db
from ..models import Alert

DOUBLE_GATE_SCAN = "double_gate_scan"
TWO_CLASSES_SAME_TIME = "two_classes_same_time"
MANUAL_ENTRY_LIMIT = "manual_entry_limit"
ALERT_TYPES = (DOUBLE_GATE_SCAN, TWO_CLASSES_SAME_TIME, MANUAL_ENTRY_LIMIT)


def raise_alert(
    alert_type: str,
    *,
    student_id: int | None,
    card_uid: str | None,
    details: dict,
    dedupe_key: str,
) -> Alert | None:
    """Creates the alert unless the same incident was already reported."""
    existing = db.session.scalar(db.select(Alert).where(Alert.dedupe_key == dedupe_key))
    if existing is not None:
        return None
    alert = Alert(
        alert_type=alert_type,
        student_id=student_id,
        card_uid=card_uid,
        details=details,
        dedupe_key=dedupe_key,
    )
    db.session.add(alert)
    db.session.flush()
    return alert
