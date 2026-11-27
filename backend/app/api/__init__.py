"""Admin REST API used by the Flutter app: /api/v1/..."""
from flask import Blueprint

bp = Blueprint("api", __name__, url_prefix="/api/v1")

from . import (  # noqa: E402,F401  (registers the routes)
    academics,
    alerts,
    attendance,
    auth,
    cards,
    dashboard,
    devices,
    exams,
    fee_plans,
    imports,
    reference,
    reports,
    students,
)
