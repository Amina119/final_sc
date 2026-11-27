import io
import secrets
from datetime import timedelta

from flask import current_app, jsonify, request, send_file

from ..errors import Forbidden, NotFound, ValidationError
from ..extensions import db
from ..models import Import, ImportPreview
from ..security import FINANCE, SUPER_ADMIN, current_user, roles_required
from ..services import imports as svc
from ..services.serializers import import_json
from ..utils import fmt_dt, now, paginate_query
from . import bp

XLSX = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"


def _check_type(import_type: str) -> None:
    if import_type not in svc.COLUMNS:
        raise ValidationError("type must be students or payments", {"type": "invalid"})
    # Students: super admin only. Payments: super admin and finance.
    if import_type == "students" and current_user().role != SUPER_ADMIN:
        raise Forbidden("Only a super admin can import students")


def _purge_expired() -> None:
    db.session.execute(db.delete(ImportPreview).where(ImportPreview.expires_at < now()))


@bp.get("/imports/templates/<import_type>")
@roles_required(SUPER_ADMIN, FINANCE)
def import_template(import_type):
    _check_type(import_type)
    return send_file(io.BytesIO(svc.template(import_type)), mimetype=XLSX, as_attachment=True,
                     download_name=f"{import_type}_template.xlsx")


@bp.post("/imports/preview")
@roles_required(SUPER_ADMIN, FINANCE)
def import_preview():
    import_type = (request.form.get("type") or "").strip()
    _check_type(import_type)
    upload = request.files.get("file")
    if upload is None or not upload.filename:
        raise ValidationError("file is required", {"file": "required"})
    rows = svc.validate(import_type, svc.read_rows(upload.filename, upload.read()))
    if not rows:
        raise ValidationError("The file has no data rows", {"file": "empty"})
    _purge_expired()
    preview = ImportPreview(
        id=secrets.token_hex(8),
        import_type=import_type,
        file_name=upload.filename[:255],
        rows=rows,
        created_by_id=current_user().id,
        expires_at=now() + timedelta(minutes=current_app.config["IMPORT_PREVIEW_MINUTES"]),
    )
    db.session.add(preview)
    db.session.commit()
    ok = sum(1 for r in rows if r["status"] == "ok")
    return jsonify(
        preview_id=preview.id,
        type=import_type,
        file_name=preview.file_name,
        rows_total=len(rows),
        rows_ok=ok,
        rows_rejected=len(rows) - ok,
        rows=svc.public_rows(rows),
        expires_at=fmt_dt(preview.expires_at),
    )


def _preview_or_404(preview_id: str) -> ImportPreview:
    preview = db.session.get(ImportPreview, preview_id)
    if preview is None or preview.expires_at < now():
        raise NotFound("Preview not found or expired, upload the file again")
    _check_type(preview.import_type)
    return preview


@bp.post("/imports/<preview_id>/confirm")
@roles_required(SUPER_ADMIN, FINANCE)
def import_confirm(preview_id):
    preview = _preview_or_404(preview_id)
    record = Import(import_type=preview.import_type, file_name=preview.file_name,
                    uploaded_by_id=current_user().id)
    db.session.add(record)
    db.session.flush()
    saved, rejected = svc.apply(preview.import_type, preview.rows, record.id)
    record.rows_ok, record.rows_rejected = saved, rejected
    db.session.delete(preview)
    db.session.commit()
    return jsonify(import_id=record.id, rows_saved=saved, rows_rejected=rejected)


@bp.delete("/imports/<preview_id>")
@roles_required(SUPER_ADMIN, FINANCE)
def import_cancel(preview_id):
    preview = db.session.get(ImportPreview, preview_id)
    if preview is not None:
        _check_type(preview.import_type)
        db.session.delete(preview)
        db.session.commit()
    return "", 204


@bp.get("/imports")
@roles_required(SUPER_ADMIN, FINANCE)
def import_history():
    q = db.select(Import)
    import_type = request.args.get("type")
    if import_type:
        q = q.where(Import.import_type == import_type)
    return jsonify(paginate_query(q.order_by(Import.created_at.desc(), Import.id.desc()),
                                  import_json))
