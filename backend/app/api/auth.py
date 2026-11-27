from flask import jsonify

from ..errors import Unauthorized, ValidationError
from ..extensions import db
from ..models import AdminUser
from ..security import (
    current_user,
    hash_password,
    issue_token,
    login_required,
    revoke_current_token,
    verify_password,
)
from ..services.serializers import user_json
from ..utils import body, req_str
from . import bp


@bp.post("/auth/login")
def login():
    data = body()
    email = (req_str(data, "email", 160) or "").lower()
    password = req_str(data, "password", 200)
    user = db.session.scalar(db.select(AdminUser).where(AdminUser.email == email))
    if user is None or not user.is_active or not verify_password(user.password_hash, password):
        raise Unauthorized("Invalid email or password")
    token, expires_in = issue_token(user)
    return jsonify(
        access_token=token, token_type="Bearer", expires_in=expires_in, user=user_json(user)
    )


@bp.post("/auth/logout")
@login_required
def logout():
    revoke_current_token()
    return "", 204


@bp.get("/auth/me")
@login_required
def me():
    return jsonify(user_json(current_user()))


@bp.patch("/auth/me")
@login_required
def update_me():
    user = current_user()
    user.full_name = req_str(body(), "full_name", 120)
    db.session.commit()
    return jsonify(user_json(user))


@bp.post("/auth/change-password")
@login_required
def change_password():
    data = body()
    user = current_user()
    current = req_str(data, "current_password", 200)
    new = req_str(data, "new_password", 200)
    if not verify_password(user.password_hash, current):
        raise ValidationError(
            "Current password is incorrect", {"current_password": "incorrect"}
        )
    if len(new) < 8:
        raise ValidationError(
            "The new password must have at least 8 characters",
            {"new_password": "min 8 characters"},
        )
    user.password_hash = hash_password(new)
    db.session.commit()
    return "", 204
