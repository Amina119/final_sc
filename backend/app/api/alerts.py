from flask import jsonify, request

from ..errors import ValidationError
from ..extensions import db
from ..models import Alert
from ..security import current_user, login_required
from ..services.alerts import ALERT_TYPES
from ..services.serializers import alert_json
from ..utils import get_or_404, now, paginate_query
from . import bp


@bp.get("/alerts")
@login_required
def list_alerts():
    q = db.select(Alert)
    status = request.args.get("status", "open")
    if status == "open":
        q = q.where(Alert.reviewed_at.is_(None))
    elif status == "reviewed":
        q = q.where(Alert.reviewed_at.is_not(None))
    elif status != "all":
        raise ValidationError("status must be open, reviewed or all", {"status": "invalid"})
    alert_type = request.args.get("type")
    if alert_type:
        if alert_type not in ALERT_TYPES:
            raise ValidationError("Unknown alert type", {"type": "invalid"})
        q = q.where(Alert.alert_type == alert_type)
    return jsonify(paginate_query(q.order_by(Alert.created_at.desc(), Alert.id.desc()), alert_json))


@bp.post("/alerts/<int:alert_id>/review")
@login_required
def review_alert(alert_id):
    alert = get_or_404(Alert, alert_id, "Alert")
    if alert.reviewed_at is None:
        alert.reviewed_at = now()
        alert.reviewed_by_id = current_user().id
        db.session.commit()
    return jsonify(alert_json(alert))
