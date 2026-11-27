from flask import jsonify, request

from ..errors import BusinessRule, Conflict, ValidationError
from ..extensions import db
from ..models import FeeInstallment, FeePlan, Level, Speciality
from ..security import FINANCE, SUPER_ADMIN, roles_required
from ..services.serializers import fee_plan_json
from ..utils import body, get_or_404, parse_date, req_int, req_str
from . import bp


@bp.get("/fee-plans")
@roles_required(SUPER_ADMIN, FINANCE)
def list_fee_plans():
    q = db.select(FeePlan)
    year = request.args.get("academic_year")
    if year:
        q = q.where(FeePlan.academic_year == year)
    q = q.order_by(FeePlan.academic_year.desc(), FeePlan.level_id, FeePlan.speciality_id)
    return jsonify([fee_plan_json(p) for p in db.session.scalars(q)])


def _apply(plan: FeePlan, data: dict) -> None:
    year = req_str(data, "academic_year", 9)
    parts = year.split("-")
    if len(parts) != 2 or not all(p.isdigit() for p in parts) or int(parts[1]) != int(parts[0]) + 1:
        raise ValidationError("academic_year must look like 2026-2027", {"academic_year": "invalid"})
    level_id = req_int(data, "level_id")
    speciality_id = req_int(data, "speciality_id")
    get_or_404(Level, level_id, "Level")
    get_or_404(Speciality, speciality_id, "Speciality")
    total = req_int(data, "total_amount", minimum=0)
    grace = req_int(data, "grace_days", required=False, minimum=0) or 0
    raw = data.get("installments")
    if not isinstance(raw, list) or not raw:
        raise ValidationError("At least one installment is required", {"installments": "required"})
    items = []
    for i, inst in enumerate(raw):
        if not isinstance(inst, dict):
            raise ValidationError("Invalid installment", {"installments": "invalid"})
        amount = req_int(inst, "amount", minimum=1)
        due = parse_date(inst.get("due_date"), f"installments[{i}].due_date")
        items.append((due, amount))
    if sum(a for _, a in items) != total:
        raise BusinessRule("Installments do not add up to total_amount",
                           {"installments": "must add up to total_amount"})
    duplicate = db.session.scalar(
        db.select(FeePlan.id).where(
            FeePlan.academic_year == year, FeePlan.level_id == level_id,
            FeePlan.speciality_id == speciality_id, FeePlan.id != (plan.id or 0),
        )
    )
    if duplicate is not None:
        raise Conflict("A fee plan already exists for this year, level and speciality")
    plan.academic_year, plan.level_id, plan.speciality_id = year, level_id, speciality_id
    plan.total_amount, plan.grace_days = total, grace
    plan.installments.clear()
    db.session.flush()
    # Numbered by due date.
    for number, (due, amount) in enumerate(sorted(items), start=1):
        plan.installments.append(FeeInstallment(number=number, amount=amount, due_date=due))


@bp.post("/fee-plans")
@roles_required(SUPER_ADMIN, FINANCE)
def create_fee_plan():
    plan = FeePlan()
    _apply(plan, body())
    db.session.add(plan)
    db.session.commit()
    return jsonify(fee_plan_json(plan)), 201


@bp.put("/fee-plans/<int:plan_id>")
@roles_required(SUPER_ADMIN, FINANCE)
def update_fee_plan(plan_id):
    plan = get_or_404(FeePlan, plan_id, "Fee plan")
    _apply(plan, body())
    db.session.commit()
    return jsonify(fee_plan_json(plan))
