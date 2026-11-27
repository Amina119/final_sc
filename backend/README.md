# CampusPass backend (Flask)

REST API for the **CampusPass Admin** Flutter app and the **ESP32 devices** (gate,
attendance, admin). Fee status, attendance percentages and exam eligibility are
calculated here, on request, from payments and attendance records.

- Python 3.12+ · Flask 3 · SQLAlchemy 2 · Alembic migrations (Flask-Migrate)
- SQLite for development, MySQL 8 in production (`DATABASE_URL`)
- Admin auth: JWT (8 h), roles `super_admin`, `finance`, `academic`
- Device auth: one API key per device (`X-Device-Key`), stored hashed, revocable

## Run locally (Windows / macOS / Linux)

```bash
cd backend
python -m venv .venv
.venv\Scripts\activate            # macOS/Linux: source .venv/bin/activate
pip install -r requirements.txt
copy .env.example .env            # macOS/Linux: cp; then set SECRET_KEY

flask --app wsgi db upgrade       # creates instance/campuspass.db
flask --app wsgi seed-demo        # optional demo data, prints the device keys
flask --app wsgi run --host 0.0.0.0 --port 5000 --debug
```

Demo accounts (password `password`): `admin@school.cm`, `finance@school.cm`,
`academic@school.cm`, the same as the app's mock mode. For a real database use
`flask --app wsgi create-admin` instead of `seed-demo`.

Then start the Flutter app against it (from the project root):

```bash
flutter run -d windows --dart-define-from-file=config/local.json   # or -d chrome
```

`config/local.json` points to `http://127.0.0.1:5000`. On the Android emulator use
`http://10.0.2.2:5000` (cleartext HTTP is allowed in debug builds only); on a phone,
your PC's LAN IP. Release builds need HTTPS.

## Tests

```bash
python -m pytest
```

`tests/test_rules.py` covers the fee (300 000 FCFA example, grace period),
attendance and eligibility rules; `tests/test_api.py` and `tests/test_device_api.py`
cover the admin API, gate, sync-up/down, exam and card registration endpoints.

## Production (Docker + MySQL)

```bash
# backend/.env: SECRET_KEY=..., MYSQL_PASSWORD=..., REQUIRE_HTTPS=true, CORS_ORIGINS=https://admin.example
docker compose up -d --build
docker compose exec api flask create-admin
```

The API listens on port 8000; put Nginx/Caddy (or a PaaS) in front for HTTPS.
Migrations run at container start. Schedule `flask cleanup` daily, and a daily
`mysqldump` backup of the `mysql_data` volume.

Schema changes: edit `app/models.py`, then `flask --app wsgi db migrate -m "..."` and
review the generated file in `migrations/versions/`.

## Business rules

| Rule | Where |
|---|---|
| Fee status OK when paid ≥ installments whose due date + grace days has passed | `services/rules.py` `compute_fees` |
| Only payments of the current academic year (from `ACADEMIC_YEAR_START_MONTH`) count | `services/school.py` `FeeCalculator` |
| Attendance % = present / held, lecturer-absent sessions not counted | `services/rules.py`, `services/school.py` |
| Eligible = installments due by exam date paid AND course attendance ≥ 75 %, or an override | `services/rules.py` `eligibility` |
| Manual gate entries: max 3 / student / month; entries made before the current card was active do not count | `services/gate.py` |
| Alerts: same card twice at the gate within 10 min, same card in two classes within 30 min, manual limit reached | `services/gate.py`, `services/device_ops.py` |

Thresholds are environment variables (see `.env.example`).

## Admin API (`/api/v1`, `Authorization: Bearer <jwt>`)

Errors use `{"error": {"code", "message", "fields"}}` with 400 validation, 401 not
logged in / expired, 403 role, 404, 409 duplicate, 422 business rule.
Lists return `{items, page, per_page, total, pages}` (`page`, `per_page` query params).

| Area | Endpoints | Roles |
|---|---|---|
| Auth | `POST auth/login`, `POST auth/logout`, `GET/PATCH auth/me`, `POST auth/change-password` | all |
| Reference | `GET levels`, `GET specialities` | all |
| Dashboard | `GET dashboard` | all |
| Students | `GET students` (`search, level_id, speciality_id, group_id, fee_status`), `GET students/{id}`, `/attendance`, `/campus-days?month=YYYY-MM`, `/cards`, `/exam-eligibility` | all |
| | `POST students`, `PUT students/{id}` | super admin |
| | `GET students/{id}/payments` | super admin, finance |
| Imports | `POST imports/preview` (multipart `type`, `file`), `POST imports/{id}/confirm`, `DELETE imports/{id}`, `GET imports`, `GET imports/templates/{students\|payments}` | students: super admin · payments: + finance |
| Fee plans | `GET/POST fee-plans`, `PUT fee-plans/{id}` | super admin, finance |
| Cards | `POST cards/{id}/disable`, `POST card-registrations`, `GET card-registrations/{id}` | super admin |
| Academics | `GET courses, lecturers, groups, groups/{id}` | all |
| | `POST/PUT courses, lecturers, groups`, `POST courses/{id}/archive`, `POST lecturers/{id}/archive`, `PUT groups/{id}/delegates`, `PUT groups/{id}/courses` | super admin, academic |
| Attendance | `GET attendance/sessions`, `GET attendance/sessions/{id}`, `GET attendance/lecturer-absences` | super admin, academic |
| Devices | `GET devices`, `POST devices/{id}/mode`, `POST devices/sync-now` | super admin, academic |
| | `POST devices`, `PUT devices/{id}`, `POST devices/{id}/regenerate-key`, `POST devices/{id}/revoke` | super admin |
| Exams | `GET exams`, `GET exams/{id}/scans`, `POST exams/{id}/sync` | all |
| | `POST exams` | super admin, academic |
| | `POST exams/{id}/overrides` | super admin, finance |
| Alerts | `GET alerts?status=open\|reviewed&type=`, `POST alerts/{id}/review` | all |
| Reports | `GET reports/{low-attendance\|overdue-fees\|exam-list}?format=xlsx\|pdf&level_id&group_id&course_id&exam_id&from&to&threshold` | per report |

## Device API (`/api/v1/device`, header `X-Device-Key: dk_live_...`)

Keys are shown once, when a device is registered or its key is regenerated in the app.
A revoked key gets `401`. Times are local school time `YYYY-MM-DDTHH:MM:SS`.

**Offline + sync.** Devices keep working offline with the last sync-down data and
store their scans. Every stored item gets a `client_ref` unique on the device
(e.g. `"GATE-01-000123"`); sync-up can be repeated safely, already-saved items are
reported as duplicates.

### `GET /me`: heartbeat, every 1–5 minutes

```json
{"id": 1, "device_code": "GATE-01", "device_type": "gate", "mode": "gate", "group": null,
 "server_time": "2026-11-27T07:40:00", "last_sync_at": "2026-11-26T18:02:00",
 "sync_requested": false}
```

When `sync_requested` is true (admin pressed *Sync now*, changed the mode, created an
exam or override, or it is an exam morning and the device has not synced today), do a
sync-up then a sync-down. Devices whose `/me` was not seen for 15 min show offline.

### `POST /gate/check` (gate): live check

```json
{"card_uid": "04A10000"}            // or {"matricule": "ICTU20241001"} from the keypad
```

```json
{"signal": "OK", "message": "Fees OK", "method": "card",
 "student": {"id": 1, "matricule": "ICTU20241001", "full_name": "Aminatou Ndongo", "photo_url": null},
 "fee_status": "OK", "amount_paid": 300000, "amount_left": 0, "amount_due_now": 200000,
 "amount_overdue": 0, "duplicate": false, "log_id": 812}
```

`signal`: `OK`, `NOT_OK`, `UNKNOWN` (unknown card/matricule), `DISABLED` (lost card),
`LIMIT_REACHED` (manual entries over the monthly limit: see the administration).
Manual entries also return `manual_entries_this_month` and `manual_entries_left`.
Each check is logged and the first one of the day is the student's campus presence.

### `POST /sync-up` (all types): upload what was stored offline

```json
{
  "gate_scans": [
    {"client_ref": "GATE-01-000123", "card_uid": "04A10000", "scanned_at": "2026-11-27T07:42:10"},
    {"client_ref": "GATE-01-000124", "matricule": "ICTU20241005", "scanned_at": "2026-11-27T07:43:00"}
  ],
  "attendance_sessions": [{
    "client_ref": "ATT-L2SWE-A-2026-11-27-1",
    "session_date": "2026-11-27", "started_at": "2026-11-27T08:00:00",
    "course_id": 3, "lecturer_id": 2,
    "opened_by_role": "delegate", "opened_by_card_uid": "04A1A3F8",
    "lecturer_absent": false, "is_confirmed": true,
    "records": [
      {"card_uid": "04A1A3F8", "status": "present", "method": "card", "marked_at": "2026-11-27T08:03:12"},
      {"matricule": "ICTU20241010", "status": "present", "method": "manual", "marked_at": "2026-11-27T08:10:00"}
    ]
  }],
  "exam_scans": [
    {"client_ref": "ATT-L2NET-A-E4-0001", "exam_id": 4, "card_uid": "04A1F00D", "scanned_at": "2026-11-27T07:31:00"}
  ]
}
```

```json
{"device_id": 1, "received_at": "2026-11-27T18:00:03",
 "gate_scans": {"saved": 2, "duplicates": 0, "rejected": []},
 "attendance_sessions": {"saved": 1, "duplicates": 0, "rejected": []},
 "exam_scans": {"saved": 1, "duplicates": 0, "rejected": []}}
```

Sessions: the group is the device's group; `course_code` may replace `course_id`,
`lecturer_card_uid` may replace `lecturer_id` (default: the lecturer assigned to the
course). Records identify students by `card_uid`, `matricule` or `student_id`. A
confirmed session marks every student of the group without a record as absent.
Re-sending a session with the same `client_ref` updates it. Sessions can also be sent
one by one with `POST /attendance/sessions` (same body as one item).

### `GET /sync-down`: current data for the device's mode

- **gate**: `students[]` (`matricule, full_name, fee_status, amount_paid, amount_left,
  amount_due_now, card_uids[], manual_entries_this_month`) and `disabled_cards[]`.
- **attendance**: `group`, `students[]` (with `card_uids`), `courses[]` with their
  lecturer (and lecturer `card_uid`), `unlock_cards[]` (delegate, assistant and
  lecturer cards allowed to open the class).
- **exam** (attendance/admin devices): `exams[]` of today and tomorrow on this device,
  each with `candidates[]` (`matricule, card_uids, is_eligible, reason, override_applied`).
- **registration** (admin device): `pending_registration`.

All include `device`, `generated_at` and `settings` (`manual_entry_limit`,
`attendance_min_pct`). A sync-down clears `sync_requested`.

### `POST /exams/check` (attendance/admin in exam mode): live check

```json
{"card_uid": "04A1F00D"}                 // optional "exam_id" if several exams today
```

```json
{"signal": "NOT_ELIGIBLE", "exam_id": 4, "hall": "Amphi 300",
 "student": {"id": 38, "matricule": "ICTU20241038", "full_name": "...", "photo_url": null},
 "is_eligible": false, "fees_ok": false, "attendance_pct": 92.0, "attendance_ok": true,
 "reason": "fees: 50000 left", "override_applied": false, "duplicate": false}
```

`signal`: `ELIGIBLE`, `NOT_ELIGIBLE`, `UNKNOWN`, `DISABLED`. Every check is saved as
an exam scan (the exam attendance list).

### Card registration (admin device in registration mode)

1. The admin picks a student and the admin device in the app (`POST card-registrations`).
2. The device polls `GET /card-registrations/pending` → `{"pending": {"id", "student": {...}, "expires_at"}}`
   and shows the student's name.
3. When a card is tapped: `POST /card-registrations/tap` `{"card_uid": "04B2C3D4"}` →
   `{"status": "completed"}` or `{"status": "rejected", "message": "card already in use"}`.
   The student's previous active card is disabled (`replaced`). The app polls the
   registration and shows the result. Pending registrations expire after 2 minutes.
