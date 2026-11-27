"""Unit tests of the calculation rules (APP-11, 21, 28, 33)."""
from datetime import date

from app.services.rules import Installment, attendance_pct, compute_fees, eligibility

# The 300 000 FCFA example: three installments of 100 000.
PLAN = [
    Installment(1, 100000, date(2026, 10, 15)),
    Installment(2, 100000, date(2027, 1, 15)),
    Installment(3, 100000, date(2027, 3, 15)),
]


def fees(paid, on, grace=0):
    return compute_fees(300000, PLAN, grace, paid, on)


def test_nothing_due_yet_is_ok():
    r = fees(0, date(2026, 10, 1))
    assert r["fee_status"] == "OK"
    assert r["amount_due_now"] == 0
    assert r["amount_left"] == 300000
    assert r["next_due_date"] == "2026-10-15"


def test_first_installment_paid_is_ok_after_first_due_date():
    r = fees(100000, date(2026, 11, 1))
    assert r["fee_status"] == "OK"
    assert r["amount_due_now"] == 100000
    assert r["amount_left"] == 200000
    assert r["next_due_date"] == "2027-01-15"
    assert [i["is_covered"] for i in r["installments"]] == [True, False, False]


def test_not_ok_when_second_installment_due_and_unpaid():
    r = fees(100000, date(2027, 2, 1))
    assert r["fee_status"] == "NOT_OK"
    assert r["amount_due_now"] == 200000
    assert r["amount_overdue"] == 100000


def test_partial_payment_is_not_ok():
    assert fees(99999, date(2026, 10, 16))["fee_status"] == "NOT_OK"


def test_due_date_itself_counts_as_due():
    assert fees(0, date(2026, 10, 15))["fee_status"] == "NOT_OK"


def test_grace_period_delays_not_ok():
    assert fees(0, date(2026, 10, 20), grace=7)["fee_status"] == "OK"
    assert fees(0, date(2026, 10, 22), grace=7)["fee_status"] == "NOT_OK"
    # amount_due_now ignores the grace period: it is what is owed by today.
    assert fees(0, date(2026, 10, 20), grace=7)["amount_due_now"] == 100000


def test_fully_paid():
    r = fees(300000, date(2027, 6, 1))
    assert r["fee_status"] == "OK"
    assert r["amount_left"] == 0
    assert r["next_due_date"] is None


def test_overpayment_never_negative():
    assert fees(350000, date(2027, 6, 1))["amount_left"] == 0


def test_attendance_pct():
    assert attendance_pct(3, 4) == 75.0
    assert attendance_pct(2, 3) == 66.7
    assert attendance_pct(0, 0) == 0.0


def elig(**kw):
    base = dict(amount_paid=100000, due_by_exam=100000, sessions_present=3, sessions_held=4,
                min_pct=75, has_override=False)
    base.update(kw)
    return eligibility(**base)


def test_eligible_when_fees_and_attendance_ok():
    r = elig()
    assert r["is_eligible"] and r["fees_ok"] and r["attendance_ok"]
    assert r["reason"] is None


def test_fees_reason():
    r = elig(amount_paid=50000)
    assert not r["is_eligible"]
    assert r["reason"] == "fees: 50000 left"


def test_attendance_reason():
    r = elig(sessions_present=2, sessions_held=4)
    assert not r["is_eligible"]
    assert r["reason"] == "attendance 50%"


def test_exactly_75_percent_is_ok():
    assert elig(sessions_present=3, sessions_held=4)["attendance_ok"]


def test_no_session_held_does_not_block():
    assert elig(sessions_present=0, sessions_held=0)["attendance_ok"]


def test_override_makes_eligible_but_keeps_reason():
    r = elig(amount_paid=0, has_override=True)
    assert r["is_eligible"]
    assert not r["fees_ok"]
    assert r["reason"].startswith("fees")
