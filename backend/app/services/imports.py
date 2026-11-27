"""Students / payments Excel imports: template, preview, confirm (APP-07, 10, 27)."""
from __future__ import annotations

import csv
import io
from datetime import date, datetime

from openpyxl import Workbook, load_workbook
from openpyxl.styles import Font, PatternFill
from sqlalchemy import func

from ..errors import ValidationError
from ..extensions import db
from ..models import Group, Level, Payment, Speciality, Student
from ..utils import academic_year_of, current_academic_year

COLUMNS = {
    "students": ["matricule", "full_name", "level", "speciality", "group"],
    "payments": ["matricule", "amount", "payment_date", "receipt_no"],
}
REQUIRED = {
    "students": ["matricule", "full_name", "level", "speciality"],
    "payments": ["matricule", "amount", "payment_date", "receipt_no"],
}
ALIASES = {
    "name": "full_name",
    "nom": "full_name",
    "student_name": "full_name",
    "niveau": "level",
    "specialite": "speciality",
    "spécialité": "speciality",
    "specialty": "speciality",
    "groupe": "group",
    "class": "group",
    "montant": "amount",
    "date": "payment_date",
    "receipt": "receipt_no",
    "receipt_number": "receipt_no",
    "recu": "receipt_no",
}
EXAMPLES = {
    "students": ["ICTU20251001", "Jane Doe", "Level 1", "SWE", "L1 SWE A"],
    "payments": ["ICTU20251001", 100000, date(2026, 10, 15), "R-0001"],
}


def template(import_type: str) -> bytes:
    wb = Workbook()
    ws = wb.active
    ws.title = import_type
    ws.append(COLUMNS[import_type])
    for cell in ws[1]:
        cell.font = Font(bold=True, color="FFFFFF")
        cell.fill = PatternFill("solid", fgColor="1F4E79")
    ws.append(EXAMPLES[import_type])
    if import_type == "payments":
        ws["C2"].number_format = "yyyy-mm-dd"
    for col in "ABCDE":
        ws.column_dimensions[col].width = 22
    notes = wb.create_sheet("Instructions")
    lines = {
        "students": [
            "One row per student; row 2 is an example, replace it.",
            "matricule: unique id. An existing matricule is UPDATED (level, speciality, group, name).",
            "level: level name, e.g. 'Level 1'. speciality: code, e.g. 'SWE'.",
            f"group: group name of the {current_academic_year()} academic year (optional).",
        ],
        "payments": [
            "One row per payment; row 2 is an example, replace it.",
            "Each row creates a new payment, existing payments are never changed.",
            "amount: whole FCFA amount. payment_date: date (YYYY-MM-DD or DD/MM/YYYY).",
            "receipt_no: unique receipt number (a receipt can only be imported once).",
        ],
    }[import_type]
    for line in lines:
        notes.append([line])
    notes.column_dimensions["A"].width = 100
    out = io.BytesIO()
    wb.save(out)
    return out.getvalue()


# ---- Reading files --------------------------------------------------------------------


def _norm_header(value) -> str:
    key = str(value or "").strip().lower().replace(" ", "_").replace("-", "_")
    return ALIASES.get(key, key)


def read_rows(file_name: str, content: bytes) -> list[tuple[int, dict]]:
    """Returns [(excel_row_number, {column: value})], skipping blank rows."""
    lower = file_name.lower()
    if lower.endswith(".csv"):
        text = content.decode("utf-8-sig", errors="replace")
        sample = text[:2048]
        dialect = csv.Sniffer().sniff(sample, delimiters=",;") if sample else csv.excel
        table = list(csv.reader(io.StringIO(text), dialect))
    elif lower.endswith((".xlsx", ".xlsm")):
        try:
            wb = load_workbook(io.BytesIO(content), read_only=True, data_only=True)
        except Exception:
            raise ValidationError("The file is not a valid Excel file", {"file": "invalid"}) from None
        ws = wb.worksheets[0]
        table = [list(r) for r in ws.iter_rows(values_only=True)]
    else:
        raise ValidationError("Upload an .xlsx or .csv file", {"file": "unsupported type"})

    if not table:
        raise ValidationError("The file is empty", {"file": "empty"})
    headers = [_norm_header(h) for h in table[0]]
    rows = []
    for index, values in enumerate(table[1:], start=2):
        if all(v in (None, "") or (isinstance(v, str) and not v.strip()) for v in values):
            continue
        rows.append((index, {h: v for h, v in zip(headers, values) if h}))
    return rows


def _text(value) -> str:
    if value is None:
        return ""
    if isinstance(value, float) and value.is_integer():
        value = int(value)
    return str(value).strip()


def _json_value(value):
    if isinstance(value, datetime):
        return value.date().isoformat()
    if isinstance(value, date):
        return value.isoformat()
    if isinstance(value, float) and value.is_integer():
        return int(value)
    return value


# ---- Validation -------------------------------------------------------------------------


def _check_headers(import_type: str, rows: list[tuple[int, dict]]) -> None:
    present = set()
    for _, r in rows[:1]:
        present = set(r.keys())
    missing = [c for c in REQUIRED[import_type] if c not in present]
    if rows and missing:
        raise ValidationError(
            f"Missing column(s): {', '.join(missing)}. Use the template.",
            {"file": "missing columns: " + ", ".join(missing)},
        )


def validate(import_type: str, rows: list[tuple[int, dict]]) -> list[dict]:
    _check_headers(import_type, rows)
    if import_type == "students":
        return _validate_students(rows)
    return _validate_payments(rows)


def _lookups():
    levels = {l.name.lower(): l for l in db.session.scalars(db.select(Level))}
    for l in list(levels.values()):
        digits = "".join(ch for ch in l.name if ch.isdigit())
        if digits:
            levels.setdefault(digits, l)
    specs = {}
    for s in db.session.scalars(db.select(Speciality)):
        specs[s.code.lower()] = s
        specs[s.name.lower()] = s
    year = current_academic_year()
    groups = {
        g.name.lower(): g
        for g in db.session.scalars(db.select(Group).where(Group.academic_year == year))
    }
    return levels, specs, groups


def _validate_students(rows) -> list[dict]:
    levels, specs, groups = _lookups()
    existing = {
        m.lower()
        for m in db.session.scalars(db.select(Student.matricule))
    }
    seen: set[str] = set()
    out = []
    for row_no, raw in rows:
        data = {c: _json_value(raw.get(c)) for c in COLUMNS["students"]}
        data = {k: ("" if v is None else v) for k, v in data.items()}
        errors = []
        matricule = _text(raw.get("matricule"))
        name = _text(raw.get("full_name"))
        if not matricule:
            errors.append("matricule is required")
        elif matricule.lower() in seen:
            errors.append("matricule appears twice in the file")
        if not name:
            errors.append("full_name is required")
        level = levels.get(_text(raw.get("level")).lower())
        if level is None:
            errors.append("unknown level")
        spec = specs.get(_text(raw.get("speciality")).lower())
        if spec is None:
            errors.append("unknown speciality")
        group = None
        group_name = _text(raw.get("group"))
        if group_name:
            group = groups.get(group_name.lower())
            if group is None:
                errors.append("unknown group")
            elif level and spec and (group.level_id != level.id or group.speciality_id != spec.id):
                errors.append("group does not match level and speciality")
        if matricule:
            seen.add(matricule.lower())
        row = {"row": row_no, "status": "error" if errors else "ok", "data": data}
        if errors:
            row["errors"] = errors
        else:
            row["action"] = "update" if matricule.lower() in existing else "create"
            row["resolved"] = {
                "matricule": matricule,
                "full_name": name,
                "level_id": level.id,
                "speciality_id": spec.id,
                "group_id": group.id if group else None,
            }
        out.append(row)
    return out


def _validate_payments(rows) -> list[dict]:
    from ..utils import parse_date

    students = {
        m.lower(): sid
        for sid, m in db.session.execute(db.select(Student.id, Student.matricule))
    }
    used_receipts = {r.lower() for r in db.session.scalars(db.select(Payment.receipt_no))}
    seen: set[str] = set()
    out = []
    for row_no, raw in rows:
        data = {c: _json_value(raw.get(c)) for c in COLUMNS["payments"]}
        data = {k: v for k, v in data.items() if v not in (None, "")}
        errors = []
        matricule = _text(raw.get("matricule"))
        student_id = students.get(matricule.lower()) if matricule else None
        if not matricule:
            errors.append("matricule is required")
        elif student_id is None:
            errors.append("unknown matricule")

        amount = None
        raw_amount = raw.get("amount")
        if raw_amount in (None, ""):
            errors.append("amount is required")
        else:
            try:
                text = _text(raw_amount).replace(" ", "").replace(" ", "").replace(",", "")
                amount = int(float(text))
                if amount <= 0 or float(text) != amount:
                    raise ValueError
            except ValueError:
                errors.append("amount must be a positive whole number")
                amount = None

        paid_on = None
        try:
            paid_on = parse_date(raw.get("payment_date"), "payment_date")
        except ValidationError as e:
            errors.append(e.message)

        receipt = _text(raw.get("receipt_no"))
        if not receipt:
            errors.append("receipt_no is required")
        elif receipt.lower() in used_receipts:
            errors.append("receipt_no already used")
        elif receipt.lower() in seen:
            errors.append("receipt_no appears twice in the file")
        if receipt:
            seen.add(receipt.lower())

        row = {"row": row_no, "status": "error" if errors else "ok", "data": data}
        if errors:
            row["errors"] = errors
        else:
            row["resolved"] = {
                "student_id": student_id,
                "amount": amount,
                "payment_date": paid_on.isoformat(),
                "receipt_no": receipt,
            }
        out.append(row)
    return out


def public_rows(rows: list[dict]) -> list[dict]:
    return [{k: v for k, v in r.items() if k != "resolved"} for r in rows]


# ---- Confirm -----------------------------------------------------------------------------


def apply(import_type: str, rows: list[dict], import_id: int) -> tuple[int, int]:
    """Re-validates (data may have changed since the preview) and saves.
    Returns (rows_saved, rows_rejected)."""
    saved = 0
    ok_rows = [r for r in rows if r["status"] == "ok"]
    rejected = len(rows) - len(ok_rows)
    if import_type == "students":
        for r in ok_rows:
            v = r["resolved"]
            student = db.session.scalar(
                db.select(Student).where(func.lower(Student.matricule) == v["matricule"].lower())
            )
            if student is None:
                student = Student(matricule=v["matricule"])
                db.session.add(student)
            # Moving up a level keeps fee and attendance history (APP-27).
            student.full_name = v["full_name"]
            student.level_id = v["level_id"]
            student.speciality_id = v["speciality_id"]
            student.group_id = v["group_id"]
            student.is_active = True
            saved += 1
    else:
        for r in ok_rows:
            v = r["resolved"]
            taken = db.session.scalar(
                db.select(Payment.id).where(func.lower(Payment.receipt_no) == v["receipt_no"].lower())
            )
            if taken is not None or db.session.get(Student, v["student_id"]) is None:
                rejected += 1
                continue
            paid_on = date.fromisoformat(v["payment_date"])
            db.session.add(
                Payment(
                    student_id=v["student_id"],
                    amount=v["amount"],
                    payment_date=paid_on,
                    academic_year=academic_year_of(paid_on),
                    receipt_no=v["receipt_no"],
                    import_id=import_id,
                )
            )
            saved += 1
    return saved, rejected
