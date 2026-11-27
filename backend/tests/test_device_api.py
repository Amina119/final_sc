"""Device API tests: gate, sync-up/down, attendance, exams, card registration."""
from datetime import timedelta

from app.utils import now, today


def dev(key):
    return {"X-Device-Key": key}


def test_device_key_required(client, school):
    assert client.get("/api/v1/device/me").status_code == 401
    assert client.get("/api/v1/device/me", headers=dev("dk_live_fake")).status_code == 401
    assert client.get("/api/v1/device/me", headers=dev(school["GATE-01"])).status_code == 200


def test_revoked_key_refused(client, school, admin):
    devices = {d["device_code"]: d for d in client.get("/api/v1/devices", headers=admin).json}
    client.post(f"/api/v1/devices/{devices['GATE-01']['id']}/revoke", headers=admin)
    assert client.get("/api/v1/device/me", headers=dev(school["GATE-01"])).status_code == 401


def test_gate_signals(client, school):
    gate = dev(school["GATE-01"])
    ok = client.post("/api/v1/device/gate/check", headers=gate, json={"card_uid": "card0001"}).json
    assert ok["signal"] == "OK"
    assert ok["student"]["matricule"] == "M001"
    assert ok["amount_paid"] == 100000 and ok["amount_left"] == 200000
    not_ok = client.post("/api/v1/device/gate/check", headers=gate, json={"card_uid": "CARD0002"}).json
    assert not_ok["signal"] == "NOT_OK"
    disabled = client.post("/api/v1/device/gate/check", headers=gate, json={"card_uid": "LOST0002"}).json
    assert disabled["signal"] == "DISABLED"
    unknown = client.post("/api/v1/device/gate/check", headers=gate, json={"card_uid": "NOPE"}).json
    assert unknown["signal"] == "UNKNOWN" and unknown["student"] is None


def test_attendance_device_cannot_use_gate(client, school):
    res = client.post("/api/v1/device/gate/check", headers=dev(school["ATT-1"]),
                      json={"card_uid": "CARD0001"})
    assert res.status_code == 403


def test_campus_presence_once_per_day(client, school, admin):
    gate = dev(school["GATE-01"])
    for _ in range(3):
        client.post("/api/v1/device/gate/check", headers=gate, json={"card_uid": "CARD0001"})
    days = client.get("/api/v1/students/1/campus-days", headers=admin).json
    assert days["count"] == 1 and days["days"] == [today().isoformat()]


def test_double_gate_scan_alert(client, school, admin):
    gate = dev(school["GATE-01"])
    client.post("/api/v1/device/gate/check", headers=gate, json={"card_uid": "CARD0001"})
    client.post("/api/v1/device/gate/check", headers=gate, json={"card_uid": "CARD0001"})
    alerts = client.get("/api/v1/alerts?status=open&type=double_gate_scan", headers=admin).json
    assert alerts["total"] == 1
    assert alerts["items"][0]["details"]["device_code"] == "GATE-01"
    alert_id = alerts["items"][0]["id"]
    client.post(f"/api/v1/alerts/{alert_id}/review", headers=admin)
    assert client.get("/api/v1/alerts?status=open", headers=admin).json["total"] == 0


def test_manual_entry_limit(client, school, admin):
    gate = dev(school["GATE-01"])
    signals = [
        client.post("/api/v1/device/gate/check", headers=gate, json={"matricule": "M001"}).json["signal"]
        for _ in range(4)
    ]
    assert signals == ["OK", "OK", "OK", "LIMIT_REACHED"]
    assert client.get("/api/v1/students/1", headers=admin).json["manual_entries_this_month"] == 3
    alerts = client.get("/api/v1/alerts?type=manual_entry_limit", headers=admin).json
    assert alerts["total"] == 1


def test_sync_up_is_idempotent(client, school, admin):
    gate = dev(school["GATE-01"])
    at = (now() - timedelta(hours=1)).isoformat()
    batch = {"gate_scans": [
        {"client_ref": "g-1", "card_uid": "CARD0001", "scanned_at": at},
        {"client_ref": "g-2", "matricule": "M002", "scanned_at": at},
        {"client_ref": "g-3", "card_uid": "CARD0002"},  # no scanned_at
        {"card_uid": "CARD0002", "scanned_at": at},  # no client_ref
    ]}
    first = client.post("/api/v1/device/sync-up", headers=gate, json=batch).json
    assert first["gate_scans"]["saved"] == 2
    assert len(first["gate_scans"]["rejected"]) == 2
    second = client.post("/api/v1/device/sync-up", headers=gate, json=batch).json
    assert second["gate_scans"]["saved"] == 0
    assert second["gate_scans"]["duplicates"] == 2
    assert client.get("/api/v1/dashboard", headers=admin).json["campus_entries_today"] == 2


def test_sync_down_gate(client, school):
    data = client.get("/api/v1/device/sync-down", headers=dev(school["GATE-01"])).json
    by_mat = {s["matricule"]: s for s in data["students"]}
    assert by_mat["M001"]["fee_status"] == "OK"
    assert by_mat["M002"]["fee_status"] == "NOT_OK"
    assert by_mat["M001"]["card_uids"] == ["CARD0001"]
    assert "LOST0002" in data["disabled_cards"]


def test_sync_now_reaches_device(client, school, admin):
    gate = dev(school["GATE-01"])
    client.get("/api/v1/device/sync-down", headers=gate)
    assert client.get("/api/v1/device/me", headers=gate).json["sync_requested"] is False
    client.post("/api/v1/devices/sync-now", headers=admin, json={"all": True})
    assert client.get("/api/v1/device/me", headers=gate).json["sync_requested"] is True
    client.get("/api/v1/device/sync-down", headers=gate)
    assert client.get("/api/v1/device/me", headers=gate).json["sync_requested"] is False


def _session(ref, present_uids, absent=False, minutes=0):
    start = now().replace(hour=8, minute=0, second=0) - timedelta(days=1)
    return {
        "client_ref": ref,
        "session_date": start.date().isoformat(),
        "started_at": start.isoformat(),
        "course_id": 1,
        "opened_by_role": "delegate",
        "lecturer_absent": absent,
        "is_confirmed": True,
        "records": [
            {"card_uid": uid, "status": "present",
             "marked_at": (start + timedelta(minutes=minutes)).isoformat()}
            for uid in present_uids
        ],
    }


def test_attendance_sessions_and_percentage(client, school, admin):
    att = dev(school["ATT-1"])
    sync = {"attendance_sessions": [
        _session("s1", ["CARD0001", "CARD0002"]),
        _session("s2", ["CARD0001"]),
        _session("s3", [], absent=True),  # lecturer absent: not counted
    ]}
    res = client.post("/api/v1/device/sync-up", headers=att, json=sync).json
    assert res["attendance_sessions"]["saved"] == 3
    again = client.post("/api/v1/device/sync-up", headers=att, json=sync).json
    assert again["attendance_sessions"]["duplicates"] == 3
    a1 = client.get("/api/v1/students/1/attendance", headers=admin).json
    a2 = client.get("/api/v1/students/2/attendance", headers=admin).json
    assert (a1[0]["sessions_present"], a1[0]["sessions_held"], a1[0]["attendance_pct"]) == (2, 2, 100.0)
    assert (a2[0]["sessions_present"], a2[0]["sessions_held"], a2[0]["attendance_pct"]) == (1, 2, 50.0)
    sessions = client.get("/api/v1/attendance/sessions", headers=admin).json
    assert sessions["total"] == 3
    detail = client.get(f"/api/v1/attendance/sessions/{sessions['items'][0]['id']}", headers=admin).json
    assert "records" in detail
    absences = client.get("/api/v1/attendance/lecturer-absences", headers=admin).json
    assert absences["total"] == 1


def test_attendance_sync_down_unlock_cards(client, school, admin):
    client.put("/api/v1/groups/1/delegates", headers=admin,
               json={"delegate_student_id": 1, "assistant_student_id": 2})
    data = client.get("/api/v1/device/sync-down", headers=dev(school["ATT-1"])).json
    roles = {(u["role"], u["card_uid"]) for u in data["unlock_cards"]}
    assert roles == {("delegate", "CARD0001"), ("assistant", "CARD0002"), ("lecturer", "LECT0001")}
    assert data["courses"][0]["code"] == "SWE1101"


def _exam_setup(client, school, admin):
    devices = {d["device_code"]: d for d in client.get("/api/v1/devices", headers=admin).json}
    att_id = devices["ATT-1"]["id"]
    client.post(f"/api/v1/devices/{att_id}/mode", headers=admin, json={"mode": "exam"})
    exam = client.post("/api/v1/exams", headers=admin, json={
        "course_id": 1, "exam_date": today().isoformat(), "hall": "Amphi", "device_id": att_id,
    }).json
    return exam, dev(school["ATT-1"])


def test_exam_check_override_and_scans(client, school, admin):
    exam, att = _exam_setup(client, school, admin)
    # Exam morning: the device is asked to sync.
    assert client.get("/api/v1/device/me", headers=att).json["sync_requested"] is True
    down = client.get("/api/v1/device/sync-down", headers=att).json
    assert down["exams"][0]["id"] == exam["id"]
    assert {c["matricule"]: c["is_eligible"] for c in down["exams"][0]["candidates"]} == {
        "M001": True, "M002": False}

    ok = client.post("/api/v1/device/exams/check", headers=att, json={"card_uid": "CARD0001"}).json
    assert ok["signal"] == "ELIGIBLE"
    no = client.post("/api/v1/device/exams/check", headers=att, json={"card_uid": "CARD0002"}).json
    assert no["signal"] == "NOT_ELIGIBLE" and no["reason"] == "fees: 100000 left"

    finance = {"Authorization": admin["Authorization"]}
    override = client.post(f"/api/v1/exams/{exam['id']}/overrides", headers=finance,
                           json={"student_id": 2, "reason": "paid this morning"})
    assert override.status_code == 201
    assert override.json["approved_by"]["full_name"] == "Admin"
    again = client.post("/api/v1/device/exams/check", headers=att, json={"card_uid": "CARD0002"}).json
    assert again["signal"] == "ELIGIBLE" and again["override_applied"] is True

    scans = client.get(f"/api/v1/exams/{exam['id']}/scans", headers=admin).json
    assert scans["total"] == 3
    listed = client.get("/api/v1/exams", headers=admin).json["items"][0]
    assert (listed["scanned_count"], listed["eligible_count"]) == (2, 2)
    elig = client.get("/api/v1/students/2/exam-eligibility", headers=admin).json
    assert elig[0]["is_eligible"] is True and elig[0]["override"]["reason"] == "paid this morning"


def test_card_registration_flow(client, school, admin):
    devices = {d["device_code"]: d for d in client.get("/api/v1/devices", headers=admin).json}
    reg = client.post("/api/v1/card-registrations", headers=admin,
                      json={"student_id": 2, "device_id": devices["ADMIN-01"]["id"]}).json
    assert reg["status"] == "pending"
    adm = dev(school["ADMIN-01"])
    pending = client.get("/api/v1/device/card-registrations/pending", headers=adm).json
    assert pending["pending"]["student"]["matricule"] == "M002"

    # A card already in use is refused.
    tap = client.post("/api/v1/device/card-registrations/tap", headers=adm, json={"card_uid": "CARD0001"}).json
    assert tap["status"] == "rejected" and tap["message"] == "card already in use"

    reg = client.post("/api/v1/card-registrations", headers=admin,
                      json={"student_id": 2, "device_id": devices["ADMIN-01"]["id"]}).json
    tap = client.post("/api/v1/device/card-registrations/tap", headers=adm, json={"card_uid": "NEW00002"}).json
    assert tap["status"] == "completed"
    polled = client.get(f"/api/v1/card-registrations/{reg['id']}", headers=admin).json
    assert polled["status"] == "completed" and polled["card_uid"] == "NEW00002"
    cards = client.get("/api/v1/students/2/cards", headers=admin).json
    assert [c["status"] for c in cards if c["card_uid"] == "CARD0002"] == ["disabled"]
    gate = client.post("/api/v1/device/gate/check", headers=dev(school["GATE-01"]),
                       json={"card_uid": "CARD0002"}).json
    assert gate["signal"] == "DISABLED"


def test_disable_card(client, school, admin):
    res = client.post("/api/v1/cards/1/disable", headers=admin, json={"reason": "lost"})
    assert res.json["status"] == "disabled"
    assert client.post("/api/v1/cards/1/disable", headers=admin, json={"reason": "lost"}).status_code == 422
