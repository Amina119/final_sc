"""Device registry, modes, keys and "Sync now" (APP-18, APP-24, APP-34)."""
from flask import jsonify

from ..errors import BusinessRule, Conflict, ValidationError
from ..extensions import db
from ..models import DEVICE_MODES, DEVICE_TYPES, Device, Group
from ..security import ACADEMIC, SUPER_ADMIN, new_device_key, roles_required
from ..services.serializers import device_json
from ..utils import body, fmt_dt, get_or_404, now, req_bool, req_int, req_str
from . import bp


@bp.get("/devices")
@roles_required(SUPER_ADMIN, ACADEMIC)
def list_devices():
    rows = db.session.scalars(
        db.select(Device).order_by(Device.device_type, Device.device_code)
    ).all()
    return jsonify([device_json(d) for d in rows])


def _group_id(data: dict, device_type: str):
    group_id = req_int(data, "group_id", required=False)
    if group_id is not None:
        get_or_404(Group, group_id, "Group")
        if device_type == "gate":
            raise BusinessRule("A gate device is not assigned to a group")
    return group_id


@bp.post("/devices")
@roles_required(SUPER_ADMIN)
def register_device():
    data = body()
    code = req_str(data, "device_code", 40).upper()
    device_type = req_str(data, "device_type", 12)
    if device_type not in DEVICE_TYPES:
        raise ValidationError("device_type must be gate, attendance or admin",
                              {"device_type": "invalid"})
    if db.session.scalar(db.select(Device.id).where(Device.device_code == code)) is not None:
        raise Conflict("Device code already exists", {"device_code": "already exists"})
    key, key_hash = new_device_key()
    device = Device(device_code=code, device_type=device_type, mode=DEVICE_MODES[device_type][0],
                    group_id=_group_id(data, device_type), is_active=True, api_key_hash=key_hash)
    db.session.add(device)
    db.session.commit()
    # The clear key is returned only here and on regenerate-key.
    return jsonify({**device_json(device), "api_key": key}), 201


@bp.put("/devices/<int:device_id>")
@roles_required(SUPER_ADMIN)
def update_device(device_id):
    device = get_or_404(Device, device_id, "Device")
    data = body()
    device.group_id = _group_id(data, device.device_type)
    if "is_active" in data:
        active = req_bool(data, "is_active")
        if active and device.api_key_hash is None:
            raise BusinessRule("This device's key was revoked: regenerate a key to reactivate it")
        device.is_active = active
    device.sync_requested_at = now()  # the new assignment reaches the device on next sync
    db.session.commit()
    return jsonify(device_json(device))


@bp.post("/devices/<int:device_id>/mode")
@roles_required(SUPER_ADMIN, ACADEMIC)
def set_mode(device_id):
    device = get_or_404(Device, device_id, "Device")
    mode = req_str(body(), "mode", 12)
    if mode not in DEVICE_MODES[device.device_type]:
        raise BusinessRule(f"Mode {mode} not allowed for this device", {"mode": "not allowed"})
    device.mode = mode
    device.sync_requested_at = now()
    db.session.commit()
    return jsonify(device_json(device))


@bp.post("/devices/<int:device_id>/regenerate-key")
@roles_required(SUPER_ADMIN)
def regenerate_key(device_id):
    device = get_or_404(Device, device_id, "Device")
    key, key_hash = new_device_key()
    device.api_key_hash = key_hash
    device.is_active = True
    db.session.commit()
    return jsonify(id=device.id, device_code=device.device_code, api_key=key)


@bp.post("/devices/<int:device_id>/revoke")
@roles_required(SUPER_ADMIN)
def revoke_device(device_id):
    device = get_or_404(Device, device_id, "Device")
    device.api_key_hash = None
    device.is_active = False
    db.session.commit()
    return jsonify(device_json(device))


@bp.post("/devices/sync-now")
@roles_required(SUPER_ADMIN, ACADEMIC)
def sync_now():
    data = body()
    q = db.select(Device).where(Device.is_active.is_(True))
    if not data.get("all"):
        ids = data.get("device_ids")
        if not isinstance(ids, list) or not ids:
            raise ValidationError("Send device_ids or all: true", {"device_ids": "required"})
        q = q.where(Device.id.in_([int(i) for i in ids]))
    stamp = now()
    devices = db.session.scalars(q).all()
    for device in devices:
        device.sync_requested_at = stamp
    db.session.commit()
    # Devices see the request on their next heartbeat (GET /device/me).
    return jsonify(requested=len(devices), requested_at=fmt_dt(stamp),
                   device_ids=[d.id for d in devices])
