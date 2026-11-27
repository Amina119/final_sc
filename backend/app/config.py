"""Configuration read from environment variables (see .env.example)."""
import os
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent.parent


def _bool(name: str, default: bool) -> bool:
    value = os.environ.get(name)
    if value is None:
        return default
    return value.strip().lower() in {"1", "true", "yes", "on"}


def _int(name: str, default: int) -> int:
    value = os.environ.get(name)
    return int(value) if value not in (None, "") else default


class Config:
    SECRET_KEY = os.environ.get("SECRET_KEY", "dev-only-change-me")
    SQLALCHEMY_DATABASE_URI = os.environ.get(
        "DATABASE_URL", f"sqlite:///{BASE_DIR / 'instance' / 'campuspass.db'}"
    )
    SQLALCHEMY_ENGINE_OPTIONS = {"pool_pre_ping": True}
    SQLALCHEMY_TRACK_MODIFICATIONS = False
    JSON_SORT_KEYS = False
    MAX_CONTENT_LENGTH = 10 * 1024 * 1024  # Excel uploads

    # Comma separated list, "*" allows any origin (development only).
    CORS_ORIGINS = os.environ.get("CORS_ORIGINS", "*")

    # Local time of the school; all stored datetimes are naive local times.
    TIMEZONE = os.environ.get("TIMEZONE", "Africa/Douala")
    ACADEMIC_YEAR_START_MONTH = _int("ACADEMIC_YEAR_START_MONTH", 9)

    # Admin sessions (the app expects 8 h).
    JWT_EXPIRES_SECONDS = _int("JWT_EXPIRES_SECONDS", 8 * 3600)

    # Business rules
    ATTENDANCE_MIN_PCT = _int("ATTENDANCE_MIN_PCT", 75)
    MANUAL_ENTRY_LIMIT = _int("MANUAL_ENTRY_LIMIT", 3)
    DOUBLE_SCAN_MINUTES = _int("DOUBLE_SCAN_MINUTES", 10)
    TWO_CLASSES_MINUTES = _int("TWO_CLASSES_MINUTES", 30)
    DEVICE_ONLINE_MINUTES = _int("DEVICE_ONLINE_MINUTES", 15)
    IMPORT_PREVIEW_MINUTES = _int("IMPORT_PREVIEW_MINUTES", 30)
    CARD_REGISTRATION_MINUTES = _int("CARD_REGISTRATION_MINUTES", 2)

    # Refuse plain HTTP device/admin traffic behind a proxy (production).
    REQUIRE_HTTPS = _bool("REQUIRE_HTTPS", False)


class TestConfig(Config):
    TESTING = True
    SECRET_KEY = "test-secret-key-with-enough-length-1234"
    SQLALCHEMY_DATABASE_URI = "sqlite://"
    REQUIRE_HTTPS = False
