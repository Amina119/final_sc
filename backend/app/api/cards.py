from datetime import timedelta

from flask import current_app, jsonify

from ..errors import BusinessRule
from ..extensions import db
from ..models import Card, CardRegistration, Device, Student
from ..security import SUPER_ADMIN, current_user, roles_required
from ..services.device_ops import expire_registrations
from ..services.serializers import card_json, registration_json
from ..utils import body, get_or_404, now, req_int, req_str
from . import bp


@bp.post("/cards/<int:card_id>/disable")
@roles_required(SUPER_ADMIN)
def disable_card(card_id):
    card = get_or_404(Card, card_id, "Card")
    reason = req_str(body(), "reason", 255)
    if card.status != "active":
        raise BusinessRule("This card is already disabled")
    card.status, card.disabled_at, card.disabled_reason = "disabled", now(), reason
    db.session.commit()
    return jsonify(card_json(card))


@bp.post("/card-registrations")
@roles_required(SUPER_ADMIN)
def start_registration():
    data = body()
    student = get_or_404(Student, req_int(data, "student_id"), "Student")
    device = get_or_404(Device, req_int(data, "device_id"), "Device")
    if device.device_type != "admin" or not device.is_active:
        raise BusinessRule("Choose an active admin device")
    if device.mode != "registration":
        raise BusinessRule("Switch the admin device to registration mode first")
    # One registration at a time per device: older pending ones are cancelled.
    db.session.execute(
        db.update(CardRegistration)
        .where(CardRegistration.device_id == device.id, CardRegistration.status == "pending")
        .values(status="expired", message="replaced by a newer registration")
    )
    stamp = now()
    reg = CardRegistration(
        student_id=student.id,
        device_id=device.id,
        status="pending",
        created_by_id=current_user().id,
        created_at=stamp,
        expires_at=stamp + timedelta(minutes=current_app.config["CARD_REGISTRATION_MINUTES"]),
    )
    db.session.add(reg)
    db.session.commit()
    return jsonify(registration_json(reg)), 201


@bp.get("/card-registrations/<int:reg_id>")
@roles_required(SUPER_ADMIN)
def get_registration(reg_id):
    expire_registrations()
    db.session.commit()
    return jsonify(registration_json(get_or_404(CardRegistration, reg_id, "Registration")))
