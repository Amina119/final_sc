"""Admin JWT sessions, role checks (APP-06, APP-26) and device API keys (APP-24)."""
from __future__ import annotations

import hashlib
import secrets
import uuid
from datetime import datetime, timedelta, timezone
from functools import wraps

import jwt
from flask import current_app, g, request
from werkzeug.security import check_password_hash, generate_password_hash

from .errors import Forbidden, Unauthorized
from .extensions import db
from .models import AdminUser, Device, RevokedToken
from .utils import now

SUPER_ADMIN, FINANCE, ACADEMIC = "super_admin", "finance", "academic"
ALL_ROLES = (SUPER_ADMIN, FINANCE, ACADEMIC)


# ---- Passwords ---------------------------------------------------------------


def hash_password(password: str) -> str:
    return generate_password_hash(password)


def verify_password(password_hash: str, password: str) -> bool:
    return check_password_hash(password_hash, password)


# ---- Admin JWT ---------------------------------------------------------------


def issue_token(user: AdminUser) -> tuple[str, int]:
    expires_in = current_app.config["JWT_EXPIRES_SECONDS"]
    issued = datetime.now(timezone.utc)
    payload = {
        "sub": str(user.id),
        "role": user.role,
        "jti": uuid.uuid4().hex,
        "iat": issued,
        "exp": issued + timedelta(seconds=expires_in),
    }
    token = jwt.encode(payload, current_app.config["SECRET_KEY"], algorithm="HS256")
    return token, expires_in


def _decode(token: str) -> dict:
    try:
        return jwt.decode(token, current_app.config["SECRET_KEY"], algorithms=["HS256"])
    except jwt.ExpiredSignatureError:
        raise Unauthorized("Session expired") from None
    except jwt.InvalidTokenError:
        raise Unauthorized("Invalid token") from None


def _bearer_token() -> str:
    header = request.headers.get("Authorization", "")
    if not header.lower().startswith("bearer "):
        raise Unauthorized("Authentication required")
    return header[7:].strip()


def revoke_current_token() -> None:
    claims = g.token_claims
    expires = datetime.fromtimestamp(claims["exp"], timezone.utc)
    if db.session.get(RevokedToken, claims["jti"]) is None:
        db.session.add(
            RevokedToken(jti=claims["jti"], expires_at=expires.replace(tzinfo=None))
        )
    # Housekeeping: forget tokens that expired anyway.
    db.session.execute(
        db.delete(RevokedToken).where(
            RevokedToken.expires_at < datetime.now(timezone.utc).replace(tzinfo=None)
        )
    )
    db.session.commit()


def roles_required(*roles: str):
    """Requires a valid admin JWT; with roles, also one of those roles."""
    allowed = roles or ALL_ROLES

    def decorator(view):
        @wraps(view)
        def wrapper(*args, **kwargs):
            claims = _decode(_bearer_token())
            if db.session.get(RevokedToken, claims.get("jti")) is not None:
                raise Unauthorized("Session ended")
            user = db.session.get(AdminUser, int(claims["sub"]))
            if user is None or not user.is_active:
                raise Unauthorized("Account disabled")
            if user.role not in allowed:
                raise Forbidden("Your role cannot perform this action")
            g.user, g.token_claims = user, claims
            return view(*args, **kwargs)

        return wrapper

    return decorator


login_required = roles_required()


def current_user() -> AdminUser:
    return g.user


# ---- Device API keys -----------------------------------------------------------


def new_device_key() -> tuple[str, str]:
    """Returns (clear key shown once, sha256 stored in DB)."""
    key = "dk_live_" + secrets.token_hex(24)
    return key, hash_key(key)


def hash_key(key: str) -> str:
    return hashlib.sha256(key.encode()).hexdigest()


def device_required(*types: str):
    """Authenticates a device by its `X-Device-Key` header."""

    def decorator(view):
        @wraps(view)
        def wrapper(*args, **kwargs):
            key = request.headers.get("X-Device-Key", "").strip()
            if not key:
                header = request.headers.get("Authorization", "")
                key = header[7:].strip() if header.lower().startswith("bearer ") else ""
            if not key:
                raise Unauthorized("Device key required")
            device = db.session.scalar(
                db.select(Device).where(Device.api_key_hash == hash_key(key))
            )
            if device is None or not device.is_active:
                raise Unauthorized("Invalid or revoked device key")
            if types and device.device_type not in types:
                raise Forbidden(f"Endpoint not available for {device.device_type} devices")
            device.last_seen_at = now()
            g.device = device
            return view(*args, **kwargs)

        return wrapper

    return decorator


def current_device() -> Device:
    return g.device
