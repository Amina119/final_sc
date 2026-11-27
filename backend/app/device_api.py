"""API called by the ESP32 devices: /api/v1/device/...

Every request carries the device's own key in `X-Device-Key` (APP-24).
"""
from flask import Blueprint, current_app, jsonify

from .errors import ApiError, BusinessRule, ValidationError
from .extensions import db
from .security import current_device, device_required
from .services import device_ops, gate
from .services.school import FeeCalculator
from .utils import body, fmt_dt, now, parse_datetime

bp = Blueprint("device_api", __name__, url_prefix="/api/v1/device")


@bp.get("/me")
@device_required()
def heartbeat():
    """Heartbeat: devices call it every few minutes. Tells them their mode and
    whether they must sync now (admin "Sync now" or exam morning)."""
    device = current_device()
    payload = {
        "id": device.id,
        "device_code": device.device_code,
        "device_type": device.device_type,
        "mode": device.mode,
        "group": {"id": device.group.id, "name": device.group.name} if device.group else None,
        "server_time": fmt_dt(now()),
        "last_sync_at": fmt_dt(device.last_sync_at),
        "sync_requested": device_ops.sync_requested(device),
    }
    db.session.commit()
    return jsonify(payload)


@bp.post("/gate/check")
@device_required("gate")
def gate_check():
    """Live check of a card (`card_uid`) or a keypad matricule (`matricule`)."""
    data = body()
    result = gate.gate_check(
        current_device(),
        card_uid=data.get("card_uid"),
        matricule=data.get("matricule"),
        scanned_at=parse_datetime(data.get("scanned_at"), "scanned_at", required=False) or now(),
        client_ref=(str(data.get("client_ref")).strip() or None) if data.get("client_ref") else None,
    )
    db.session.commit()
    return jsonify(result)


@bp.post("/exams/check")
@device_required("attendance", "admin")
def exam_check():
    device = current_device()
    if device.mode != "exam":
        raise BusinessRule("The device is not in exam mode")
    result = device_ops.exam_check(device, body())
    db.session.commit()
    return jsonify(result)


@bp.post("/attendance/sessions")
@device_required("attendance")
def upload_session():
    session, created, rejected = device_ops.save_session(current_device(), body())
    db.session.commit()
    return jsonify(id=session.id, created=created, rejected_records=rejected), (201 if created else 200)


@bp.post("/sync-up")
@device_required()
def sync_up():
    """Batch upload of what the device stored offline. Each item has a
    `client_ref` unique on the device, so a repeated sync saves nothing twice
    (APP-22). Replies with what was saved, duplicated and rejected."""
    device = current_device()
    data = body()
    report = {}

    def run(kind: str, items, handler):
        saved = duplicates = 0
        rejected = []
        if items is None:
            return
        if not isinstance(items, list):
            raise ValidationError(f"{kind} must be a list", {kind: "invalid"})
        for index, item in enumerate(items):
            ref = isinstance(item, dict) and str(item.get("client_ref") or "").strip()
            if not ref:
                rejected.append({"index": index, "error": "client_ref is required"})
                continue
            try:
                with db.session.begin_nested():
                    duplicate = handler(item)
            except ApiError as e:
                rejected.append({"index": index, "client_ref": ref, "error": e.message})
                continue
            if duplicate:
                duplicates += 1
            else:
                saved += 1
        report[kind] = {"saved": saved, "duplicates": duplicates, "rejected": rejected}

    calc = FeeCalculator()

    def gate_item(item):
        if device.device_type != "gate":
            raise BusinessRule("Only gate devices upload gate scans")
        result = gate.gate_check(
            device,
            card_uid=item.get("card_uid"),
            matricule=item.get("matricule"),
            scanned_at=parse_datetime(item.get("scanned_at"), "scanned_at"),
            client_ref=str(item["client_ref"]).strip(),
            calc=calc,
        )
        return result["duplicate"]

    def session_item(item):
        if device.device_type != "attendance":
            raise BusinessRule("Only attendance devices upload sessions")
        _, created, _ = device_ops.save_session(device, item)
        return not created

    def exam_item(item):
        result = device_ops.exam_check(device, item)
        return result["duplicate"]

    run("gate_scans", data.get("gate_scans"), gate_item)
    run("attendance_sessions", data.get("attendance_sessions"), session_item)
    run("exam_scans", data.get("exam_scans"), exam_item)
    device.last_sync_at = now()
    db.session.commit()
    return jsonify(device_id=device.id, received_at=fmt_dt(now()), **report)


@bp.get("/sync-down")
@device_required()
def sync_down():
    """Current data for this device's mode (APP-23): fee statuses and cards for
    gates; group students, courses, lecturers and unlock cards for attendance
    devices; exam candidates with eligibility in exam mode."""
    payload = device_ops.sync_down(current_device())
    db.session.commit()
    return jsonify(payload)


@bp.get("/card-registrations/pending")
@device_required("admin")
def pending_registration():
    reg = device_ops.pending_registration(current_device())
    db.session.commit()
    if reg is None:
        return jsonify(pending=None)
    return jsonify(pending={
        "id": reg.id,
        "student": {"id": reg.student.id, "matricule": reg.student.matricule,
                    "full_name": reg.student.full_name},
        "expires_at": fmt_dt(reg.expires_at),
    })


@bp.post("/card-registrations/tap")
@device_required("admin")
def registration_tap():
    reg = device_ops.complete_registration(current_device(), body().get("card_uid"))
    db.session.commit()
    return jsonify(id=reg.id, status=reg.status, card_uid=reg.card_uid, message=reg.message,
                   student_id=reg.student_id)
