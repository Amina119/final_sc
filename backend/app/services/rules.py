"""Pure calculation rules (no database), unit-tested in tests/test_rules.py.

- Fee status (APP-11, APP-28): OK when the amount paid covers every
  installment whose due date + grace period has passed.
- Attendance (APP-21): sessions present / sessions held, sessions where the
  lecturer was absent are not counted.
- Exam eligibility (APP-33): every installment due by the exam date is paid
  AND attendance in the course >= the minimum (75 %), or an override exists.
"""
from __future__ import annotations

from dataclasses import dataclass
from datetime import date, timedelta


@dataclass(frozen=True)
class Installment:
    number: int
    amount: int
    due_date: date


def compute_fees(
    total_amount: int,
    installments: list[Installment],
    grace_days: int,
    amount_paid: int,
    on: date,
) -> dict:
    installments = sorted(installments, key=lambda i: (i.due_date, i.number))
    grace = timedelta(days=max(0, grace_days))
    cumulative = due_now = due_with_grace = 0
    next_due = None
    rows = []
    for inst in installments:
        cumulative += inst.amount
        is_due = inst.due_date <= on
        if is_due:
            due_now += inst.amount
        if inst.due_date + grace <= on:
            due_with_grace += inst.amount
        covered = amount_paid >= cumulative
        if not covered and next_due is None:
            next_due = inst.due_date
        rows.append(
            {
                "number": inst.number,
                "amount": inst.amount,
                "due_date": inst.due_date.isoformat(),
                "is_due": is_due,
                "is_covered": covered,
            }
        )
    return {
        "total_amount": total_amount,
        "amount_paid": amount_paid,
        "amount_left": max(0, total_amount - amount_paid),
        "amount_due_now": due_now,
        "amount_overdue": max(0, due_with_grace - amount_paid),
        "fee_status": "OK" if amount_paid >= due_with_grace else "NOT_OK",
        "next_due_date": next_due.isoformat() if next_due else None,
        "installments": rows,
    }


def amount_due_by(installments: list[Installment], on: date) -> int:
    return sum(i.amount for i in installments if i.due_date <= on)


def attendance_pct(sessions_present: int, sessions_held: int) -> float:
    if sessions_held <= 0:
        return 0.0
    return round(sessions_present * 100 / sessions_held, 1)


def eligibility(
    *,
    amount_paid: int,
    due_by_exam: int,
    sessions_present: int,
    sessions_held: int,
    min_pct: int,
    has_override: bool,
) -> dict:
    fees_ok = amount_paid >= due_by_exam
    # No session held yet in the course: attendance cannot block the student.
    pct = attendance_pct(sessions_present, sessions_held) if sessions_held else 100.0
    attendance_ok = pct >= min_pct
    reason = None
    if not fees_ok:
        reason = f"fees: {due_by_exam - amount_paid} left"
    elif not attendance_ok:
        reason = f"attendance {pct:.0f}%"
    return {
        "is_eligible": (fees_ok and attendance_ok) or has_override,
        "fees_ok": fees_ok,
        "attendance_pct": pct,
        "attendance_ok": attendance_ok,
        "reason": reason,
    }
