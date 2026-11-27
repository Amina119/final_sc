"""Admin API tests: auth, roles, students, fee plans, imports, devices, reports."""
import io
from datetime import date

from openpyxl import Workbook

from conftest import login


def test_login_wrong_password(client, school):
    res = client.post("/api/v1/auth/login", json={"email": "admin@school.cm", "password": "x"})
    assert res.status_code == 401
    assert res.json["error"]["code"] == "UNAUTHORIZED"


def test_requests_without_token_refused(client, school):
    assert client.get("/api/v1/students").status_code == 401


def test_login_me_logout(client, school):
    headers = login(client)
    me = client.get("/api/v1/auth/me", headers=headers)
    assert me.json["role"] == "super_admin"
    assert client.post("/api/v1/auth/logout", headers=headers).status_code == 204
    assert client.get("/api/v1/auth/me", headers=headers).status_code == 401


def test_change_password(client, school):
    headers = login(client)
    bad = client.post("/api/v1/auth/change-password", headers=headers,
                      json={"current_password": "nope", "new_password": "newpassword"})
    assert bad.status_code == 400
    assert bad.json["error"]["fields"] == {"current_password": "incorrect"}
    ok = client.post("/api/v1/auth/change-password", headers=headers,
                     json={"current_password": "password", "new_password": "newpassword"})
    assert ok.status_code == 204


def test_roles(client, school):
    finance = login(client, "finance@school.cm")
    academic = login(client, "academic@school.cm")
    assert client.get("/api/v1/attendance/sessions", headers=finance).status_code == 403
    assert client.get("/api/v1/fee-plans", headers=academic).status_code == 403
    assert client.get("/api/v1/students/1/payments", headers=academic).status_code == 403
    assert client.get("/api/v1/students/1/payments", headers=finance).status_code == 200
    assert client.get("/api/v1/reports/overdue-fees", headers=academic).status_code == 403
    res = client.post("/api/v1/students", headers=finance, json={})
    assert res.status_code == 403


def test_students_list_and_fee_filter(client, admin):
    res = client.get("/api/v1/students", headers=admin)
    assert res.status_code == 200
    assert res.json["total"] == 2
    assert {"items", "page", "per_page", "total", "pages"} <= res.json.keys()
    not_ok = client.get("/api/v1/students?fee_status=NOT_OK", headers=admin).json
    assert [s["matricule"] for s in not_ok["items"]] == ["M002"]
    search = client.get("/api/v1/students?search=m001", headers=admin).json
    assert search["total"] == 1


def test_student_detail(client, admin):
    s = client.get("/api/v1/students/1", headers=admin).json
    assert s["fees"]["fee_status"] == "OK"
    assert s["fees"]["amount_paid"] == 100000
    assert s["fees"]["amount_left"] == 200000
    assert s["active_card"]["card_uid"] == "CARD0001"
    assert s["speciality"]["name"] == "Software Engineering"


def test_create_student_duplicate_matricule(client, admin):
    body = {"matricule": "m001", "full_name": "X", "level_id": 1, "speciality_id": 1, "group_id": 1}
    res = client.post("/api/v1/students", headers=admin, json=body)
    assert res.status_code == 409
    body["matricule"] = "M999"
    res = client.post("/api/v1/students", headers=admin, json=body)
    assert res.status_code == 201
    assert res.json["fees"]["fee_status"] == "NOT_OK"


def test_fee_plan_must_add_up(client, admin):
    body = {"academic_year": "2030-2031", "level_id": 1, "speciality_id": 1, "total_amount": 200000,
            "grace_days": 5, "installments": [{"amount": 100000, "due_date": "2030-10-15"}]}
    res = client.post("/api/v1/fee-plans", headers=admin, json=body)
    assert res.status_code == 422
    body["installments"].append({"amount": 100000, "due_date": "2031-01-15"})
    res = client.post("/api/v1/fee-plans", headers=admin, json=body)
    assert res.status_code == 201
    assert [i["number"] for i in res.json["installments"]] == [1, 2]
    assert client.post("/api/v1/fee-plans", headers=admin, json=body).status_code == 409


def _xlsx(rows):
    wb = Workbook()
    for r in rows:
        wb.active.append(r)
    out = io.BytesIO()
    wb.save(out)
    out.seek(0)
    return out


def test_payments_import_preview_confirm(client, admin):
    file = _xlsx([
        ["matricule", "amount", "payment_date", "receipt_no"],
        ["M002", 100000, date(2026, 10, 2), "R-100"],
        ["XX999", 50000, "2026-10-02", "R-101"],
        ["M002", None, "2026-10-02", "R1"],
    ])
    res = client.post("/api/v1/imports/preview", headers=admin, content_type="multipart/form-data",
                      data={"type": "payments", "file": (file, "payments.xlsx")})
    assert res.status_code == 200, res.json
    p = res.json
    assert (p["rows_total"], p["rows_ok"], p["rows_rejected"]) == (3, 1, 2)
    assert p["rows"][1]["errors"] == ["unknown matricule"]
    assert set(p["rows"][2]["errors"]) == {"amount is required", "receipt_no already used"}
    assert "resolved" not in p["rows"][0]
    done = client.post(f"/api/v1/imports/{p['preview_id']}/confirm", headers=admin).json
    assert done["rows_saved"] == 1
    payments = client.get("/api/v1/students/2/payments", headers=admin).json
    assert payments["items"][0]["receipt_no"] == "R-100"
    history = client.get("/api/v1/imports?type=payments", headers=admin).json
    assert history["items"][0]["rows_ok"] == 1
    # The preview is gone once confirmed.
    assert client.post(f"/api/v1/imports/{p['preview_id']}/confirm", headers=admin).status_code == 404


def test_students_import_updates_existing(client, admin):
    file = _xlsx([
        ["matricule", "full_name", "level", "speciality", "group"],
        ["M001", "Paid Student Renamed", "Level 1", "SWE", "L1 SWE A"],
        ["M500", "New One", "Level 1", "SWE", ""],
        ["M501", "Bad Group", "Level 1", "SWE", "Z9"],
    ])
    p = client.post("/api/v1/imports/preview", headers=admin, content_type="multipart/form-data",
                    data={"type": "students", "file": (file, "students.xlsx")}).json
    assert [r.get("action") for r in p["rows"]] == ["update", "create", None]
    client.post(f"/api/v1/imports/{p['preview_id']}/confirm", headers=admin)
    s = client.get("/api/v1/students/1", headers=admin).json
    assert s["full_name"] == "Paid Student Renamed"
    assert s["fees"]["amount_paid"] == 100000  # history kept


def test_finance_cannot_import_students(client, school):
    finance = login(client, "finance@school.cm")
    file = _xlsx([["matricule", "full_name", "level", "speciality"]])
    res = client.post("/api/v1/imports/preview", headers=finance, content_type="multipart/form-data",
                      data={"type": "students", "file": (file, "s.xlsx")})
    assert res.status_code == 403


def test_template_download(client, admin):
    res = client.get("/api/v1/imports/templates/payments", headers=admin)
    assert res.status_code == 200
    assert "payments_template.xlsx" in res.headers["Content-Disposition"]


def test_device_register_returns_key_once(client, admin):
    res = client.post("/api/v1/devices", headers=admin,
                      json={"device_code": "gate-02", "device_type": "gate"})
    assert res.status_code == 201
    assert res.json["api_key"].startswith("dk_live_")
    listed = client.get("/api/v1/devices", headers=admin).json
    assert all("api_key" not in d for d in listed)
    dup = client.post("/api/v1/devices", headers=admin,
                      json={"device_code": "GATE-02", "device_type": "gate"})
    assert dup.status_code == 409


def test_device_mode_rules(client, admin):
    devices = {d["device_code"]: d for d in client.get("/api/v1/devices", headers=admin).json}
    gate_id = devices["GATE-01"]["id"]
    assert client.post(f"/api/v1/devices/{gate_id}/mode", headers=admin,
                       json={"mode": "exam"}).status_code == 422
    att = devices["ATT-1"]["id"]
    assert client.post(f"/api/v1/devices/{att}/mode", headers=admin,
                       json={"mode": "exam"}).json["mode"] == "exam"
    res = client.post("/api/v1/devices/sync-now", headers=admin, json={"all": True})
    assert res.json["requested"] == 3


def test_delegates(client, admin):
    res = client.put("/api/v1/groups/1/delegates", headers=admin,
                     json={"delegate_student_id": 1, "assistant_student_id": 1})
    assert res.status_code == 422
    res = client.put("/api/v1/groups/1/delegates", headers=admin,
                     json={"delegate_student_id": 1, "assistant_student_id": 2})
    assert res.json["delegate"]["matricule"] == "M001"
    assert res.json["courses"][0]["lecturer"]["full_name"] == "Dr Ngono"


def test_reports(client, admin):
    for kind in ("overdue-fees", "low-attendance", "exam-list"):
        for fmt in ("xlsx", "pdf"):
            res = client.get(f"/api/v1/reports/{kind}?format={fmt}", headers=admin)
            assert res.status_code == 200, (kind, fmt)
            assert f".{fmt}" in res.headers["Content-Disposition"]
            assert len(res.data) > 500


def test_dashboard(client, admin):
    d = client.get("/api/v1/dashboard", headers=admin).json
    assert d["students_total"] == 2
    assert d["students_ok"] == 1 and d["students_not_ok"] == 1


def test_error_envelope_on_404(client, admin):
    res = client.get("/api/v1/students/999", headers=admin)
    assert res.status_code == 404
    assert res.json == {"error": {"code": "NOT_FOUND", "message": "Student not found", "fields": {}}}
