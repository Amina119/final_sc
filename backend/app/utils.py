"""Date/time, request parsing and pagination helpers."""
from __future__ import annotations

import math
from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo

from flask import current_app, request

from .errors import NotFound, ValidationError
from .extensions import db

# ---- Time ------------------------------------------------------------------
# All datetimes are stored as naive local times of the school (TIMEZONE).


def now() -> datetime:
    tz = ZoneInfo(current_app.config["TIMEZONE"])
    return datetime.now(tz).replace(tzinfo=None, microsecond=0)


def today() -> date:
    return now().date()


def academic_year_of(d: date) -> str:
    start_month = current_app.config["ACADEMIC_YEAR_START_MONTH"]
    start = d.year if d.month >= start_month else d.year - 1
    return f"{start}-{start + 1}"


def current_academic_year() -> str:
    return academic_year_of(today())


def academic_year_bounds(year: str) -> tuple[date, date]:
    start_year = int(year.split("-")[0])
    start_month = current_app.config["ACADEMIC_YEAR_START_MONTH"]
    start = date(start_year, start_month, 1)
    end = date(start_year + 1, start_month, 1) - timedelta(days=1)
    return start, end


def fmt_date(d: date | None) -> str | None:
    return d.isoformat() if d else None


def fmt_dt(d: datetime | None) -> str | None:
    return d.replace(microsecond=0).isoformat() if d else None


def parse_date(value, field: str, required: bool = True) -> date | None:
    if value in (None, ""):
        if required:
            raise ValidationError(f"{field} is required", {field: "required"})
        return None
    if isinstance(value, datetime):
        return value.date()
    if isinstance(value, date):
        return value
    text = str(value).strip()
    for fmt in ("%Y-%m-%d", "%d/%m/%Y", "%d-%m-%Y"):
        try:
            return datetime.strptime(text, fmt).date()
        except ValueError:
            pass
    raise ValidationError(f"{field} must be a date (YYYY-MM-DD)", {field: "invalid date"})


def parse_datetime(value, field: str, required: bool = True) -> datetime | None:
    if value in (None, ""):
        if required:
            raise ValidationError(f"{field} is required", {field: "required"})
        return None
    if isinstance(value, datetime):
        return value.replace(tzinfo=None, microsecond=0)
    text = str(value).strip().replace("Z", "+00:00")
    try:
        parsed = datetime.fromisoformat(text)
    except ValueError:
        raise ValidationError(
            f"{field} must be a datetime (YYYY-MM-DDTHH:MM:SS)", {field: "invalid datetime"}
        ) from None
    if parsed.tzinfo is not None:
        tz = ZoneInfo(current_app.config["TIMEZONE"])
        parsed = parsed.astimezone(tz).replace(tzinfo=None)
    return parsed.replace(microsecond=0)


# ---- Request parsing -------------------------------------------------------


def body() -> dict:
    data = request.get_json(silent=True)
    if data is None:
        return {}
    if not isinstance(data, dict):
        raise ValidationError("JSON object expected")
    return data


def req_str(data: dict, field: str, max_len: int = 255, required: bool = True) -> str | None:
    value = data.get(field)
    if value is None or (isinstance(value, str) and not value.strip()):
        if required:
            raise ValidationError(f"{field} is required", {field: "required"})
        return None
    if not isinstance(value, (str, int)):
        raise ValidationError(f"{field} must be a string", {field: "invalid"})
    text = str(value).strip()
    if len(text) > max_len:
        raise ValidationError(f"{field} is too long", {field: f"max {max_len} characters"})
    return text


def req_int(data: dict, field: str, required: bool = True, minimum: int | None = None) -> int | None:
    value = data.get(field)
    if value in (None, ""):
        if required:
            raise ValidationError(f"{field} is required", {field: "required"})
        return None
    if isinstance(value, bool):
        raise ValidationError(f"{field} must be an integer", {field: "invalid"})
    try:
        number = int(value)
        if isinstance(value, float) and number != value:
            raise ValueError
    except (TypeError, ValueError):
        raise ValidationError(f"{field} must be an integer", {field: "invalid"}) from None
    if minimum is not None and number < minimum:
        raise ValidationError(f"{field} must be at least {minimum}", {field: f"min {minimum}"})
    return number


def req_bool(data: dict, field: str, default: bool | None = None) -> bool:
    value = data.get(field, default)
    if isinstance(value, bool):
        return value
    if value is None:
        raise ValidationError(f"{field} is required", {field: "required"})
    if isinstance(value, (int, str)) and str(value).lower() in {"1", "true", "0", "false"}:
        return str(value).lower() in {"1", "true"}
    raise ValidationError(f"{field} must be a boolean", {field: "invalid"})


def arg_int(name: str) -> int | None:
    value = request.args.get(name)
    if value in (None, ""):
        return None
    try:
        return int(value)
    except ValueError:
        raise ValidationError(f"{name} must be an integer", {name: "invalid"}) from None


def arg_bool(name: str) -> bool | None:
    value = request.args.get(name)
    if value in (None, ""):
        return None
    return value.lower() in {"1", "true", "yes"}


def arg_date(name: str) -> date | None:
    return parse_date(request.args.get(name), name, required=False)


def get_or_404(model, ident, what: str):
    obj = db.session.get(model, ident) if ident is not None else None
    if obj is None:
        raise NotFound(f"{what} not found")
    return obj


# ---- Pagination ------------------------------------------------------------


def page_args(default_per_page: int = 20) -> tuple[int, int]:
    page = max(1, arg_int("page") or 1)
    per_page = arg_int("per_page") or default_per_page
    return page, min(max(per_page, 1), 200)


def envelope(items: list, page: int, per_page: int, total: int) -> dict:
    return {
        "items": items,
        "page": page,
        "per_page": per_page,
        "total": total,
        "pages": max(1, math.ceil(total / per_page)),
    }


def paginate_query(query, serialize, default_per_page: int = 20) -> dict:
    page, per_page = page_args(default_per_page)
    total = db.session.scalar(
        db.select(db.func.count()).select_from(query.order_by(None).subquery())
    )
    rows = db.session.scalars(query.limit(per_page).offset((page - 1) * per_page)).all()
    return envelope([serialize(r) for r in rows], page, per_page, total or 0)


def paginate_list(rows: list, default_per_page: int = 20) -> dict:
    page, per_page = page_args(default_per_page)
    start = (page - 1) * per_page
    return envelope(rows[start : start + per_page], page, per_page, len(rows))
