"""Report downloads: /reports/<type>?format=xlsx|pdf&... (APP-38)."""
import io

from flask import request, send_file

from ..errors import Forbidden, NotFound, ValidationError
from ..security import ACADEMIC, FINANCE, SUPER_ADMIN, current_user, login_required
from ..services import reports as svc
from ..utils import arg_date, arg_int, today
from . import bp

ROLES = {
    "low-attendance": (SUPER_ADMIN, ACADEMIC),
    "overdue-fees": (SUPER_ADMIN, FINANCE),
    "exam-list": (SUPER_ADMIN, ACADEMIC),
}
MIME = {
    "xlsx": "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
    "pdf": "application/pdf",
}


@bp.get("/reports/<report_type>")
@login_required
def download_report(report_type):
    if report_type not in ROLES:
        raise NotFound("Unknown report")
    if current_user().role not in ROLES[report_type]:
        raise Forbidden("Your role cannot download this report")
    fmt = request.args.get("format", "xlsx")
    if fmt not in MIME:
        raise ValidationError("format must be xlsx or pdf", {"format": "invalid"})
    level_id, group_id = arg_int("level_id"), arg_int("group_id")
    frm, to = arg_date("from"), arg_date("to")
    if report_type == "low-attendance":
        threshold = arg_int("threshold") or 75
        report = svc.low_attendance(level_id, group_id, arg_int("course_id"), frm, to, threshold)
    elif report_type == "overdue-fees":
        report = svc.overdue_fees(level_id, group_id, to)
    else:
        report = svc.exam_list(arg_int("exam_id"), arg_int("course_id"), frm, to, level_id,
                               group_id)
    content = svc.to_xlsx(report) if fmt == "xlsx" else svc.to_pdf(report)
    return send_file(io.BytesIO(content), mimetype=MIME[fmt], as_attachment=True,
                     download_name=f"{report_type}_{today().isoformat()}.{fmt}")
