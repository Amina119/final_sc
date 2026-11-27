from flask import jsonify

from ..extensions import db
from ..models import Level, Speciality
from ..security import login_required
from ..services.serializers import level_ref, speciality_ref
from . import bp


@bp.get("/levels")
@login_required
def levels():
    rows = db.session.scalars(db.select(Level).order_by(Level.id)).all()
    return jsonify([level_ref(l) for l in rows])


@bp.get("/specialities")
@login_required
def specialities():
    rows = db.session.scalars(db.select(Speciality).order_by(Speciality.code)).all()
    return jsonify([speciality_ref(s, with_name=True) for s in rows])
