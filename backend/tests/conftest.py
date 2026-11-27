from datetime import date, datetime

import pytest

from app import create_app
from app.config import TestConfig
from app.extensions import db
from app.models import (
    AdminUser,
    Card,
    Course,
    Device,
    FeeInstallment,
    FeePlan,
    Group,
    GroupCourse,
    Lecturer,
    Level,
    Payment,
    Speciality,
    Student,
)
from app.security import hash_password, new_device_key
from app.utils import academic_year_of, today


@pytest.fixture()
def app():
    app = create_app(TestConfig)
    with app.app_context():
        db.create_all()
        yield app
        db.session.remove()
        db.drop_all()


@pytest.fixture()
def client(app):
    return app.test_client()


@pytest.fixture()
def school(app):
    """Small school: one group, a 300 000 FCFA plan, two students, devices."""
    t = today()
    year = academic_year_of(t)
    y = int(year[:4])
    pw = hash_password("password")
    db.session.add_all([
        AdminUser(id=1, full_name="Admin", email="admin@school.cm", role="super_admin", password_hash=pw),
        AdminUser(id=2, full_name="Finance", email="finance@school.cm", role="finance", password_hash=pw),
        AdminUser(id=3, full_name="Academic", email="academic@school.cm", role="academic", password_hash=pw),
        Level(id=1, name="Level 1"),
        Speciality(id=1, code="SWE", name="Software Engineering"),
        Lecturer(id=1, full_name="Dr Ngono", card_uid="LECT0001"),
    ])
    db.session.flush()
    db.session.add(Course(id=1, code="SWE1101", title="Programming", level_id=1, speciality_id=1))
    plan = FeePlan(academic_year=year, level_id=1, speciality_id=1, total_amount=300000, grace_days=0)
    # First installment already due, the two others far in the future.
    plan.installments = [
        FeeInstallment(number=1, amount=100000, due_date=date(y, 9, 1)),
        FeeInstallment(number=2, amount=100000, due_date=date(y + 1, 8, 30)),
        FeeInstallment(number=3, amount=100000, due_date=date(y + 1, 8, 31)),
    ]
    db.session.add(plan)
    group = Group(id=1, name="L1 SWE A", academic_year=year, level_id=1, speciality_id=1)
    group.course_links = [GroupCourse(course_id=1, lecturer_id=1)]
    db.session.add(group)
    db.session.flush()
    paid = Student(id=1, matricule="M001", full_name="Paid Student", level_id=1, speciality_id=1, group_id=1)
    unpaid = Student(id=2, matricule="M002", full_name="Unpaid Student", level_id=1, speciality_id=1, group_id=1)
    db.session.add_all([paid, unpaid])
    db.session.flush()
    db.session.add(Payment(student_id=1, amount=100000, payment_date=t, academic_year=year, receipt_no="R1"))
    db.session.add_all([
        Card(student_id=1, card_uid="CARD0001", status="active", registered_at=datetime(y, 9, 1)),
        Card(student_id=2, card_uid="CARD0002", status="active", registered_at=datetime(y, 9, 1)),
        Card(student_id=2, card_uid="LOST0002", status="disabled", registered_at=datetime(y, 9, 1),
             disabled_at=datetime(y, 9, 2), disabled_reason="lost"),
    ])
    keys = {}
    for code, dtype, mode, gid in [("GATE-01", "gate", "gate", None),
                                   ("ATT-1", "attendance", "attendance", 1),
                                   ("ADMIN-01", "admin", "registration", None)]:
        key, key_hash = new_device_key()
        keys[code] = key
        db.session.add(Device(device_code=code, device_type=dtype, mode=mode, group_id=gid,
                              api_key_hash=key_hash))
    db.session.commit()
    return keys


def login(client, email="admin@school.cm"):
    res = client.post("/api/v1/auth/login", json={"email": email, "password": "password"})
    assert res.status_code == 200, res.json
    return {"Authorization": f"Bearer {res.json['access_token']}"}


@pytest.fixture()
def admin(client, school):
    return login(client)
