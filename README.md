# CampusPass Admin

Admin mobile app (Android first, iOS-ready) for the university School Management
System. The app is a **client of the Flask REST API only**: fee status, attendance
percentages and exam eligibility are calculated by the server and only displayed here.

- Application id / bundle id: `com.aminaboubakary.campuspass_admin`
- Flutter 3.41 (Dart 3.11), Material 3, English / French, light / dark theme.

## Setup

```bash
flutter pub get
```

## Configuration (BASE_URL per environment)

The API base URL is injected at build time from a JSON file in [`config/`](config/).
No secret is stored in the app: the JWT comes from the login and is kept in the
platform keystore (`flutter_secure_storage`).

| File | ENV | BASE_URL | USE_MOCK |
|---|---|---|---|
| `config/dev.json`   | `dev`  | dev server  | `true`  (mock data) |
| `config/local.json` | `dev`  | `http://127.0.0.1:5000` (local Flask) | `false` (real API) |
| `config/prod.json`  | `prod` | prod server | `false` (real API) |

The app calls `{BASE_URL}/api/v1/...`. The Flask backend lives in [`backend/`](backend/)
(see [backend/README.md](backend/README.md) to run it). Edit `BASE_URL` (HTTPS for
release builds) to point to your Flask server, and set `USE_MOCK` to `"false"` to use it.

```bash
# Mock data (no backend needed) – also the default when no file is given
flutter run
flutter run --dart-define-from-file=config/dev.json

# Local Flask backend (desktop / web; Android emulator: BASE_URL http://10.0.2.2:5000)
flutter run -d windows --dart-define-from-file=config/local.json

# Real API
flutter run --dart-define-from-file=config/prod.json
```

### Mock mode

With `USE_MOCK=true` (or no `BASE_URL`), every repository uses an in-memory fake
backend (`lib/core/mock/mock_db.dart`) that returns the same JSON shapes as the API
contract. Demo accounts (password `password`):

| Email | Role |
|---|---|
| `admin@school.cm` | super admin |
| `finance@school.cm` | finance |
| `academic@school.cm` | academic |

Mock template/report downloads are placeholder files.

## Build the APK

```bash
# Release APK for production
flutter build apk --release --dart-define-from-file=config/prod.json
# smaller per-architecture APKs
flutter build apk --release --split-per-abi --dart-define-from-file=config/prod.json
```

Output: `build/app/outputs/flutter-apk/`. The release build is still signed with the
debug key (see `android/app/build.gradle.kts`); configure your own keystore before
publishing. iOS: `flutter build ios --dart-define-from-file=config/prod.json`
(requires macOS/Xcode).

## Tests

```bash
flutter analyze
flutter test
```

- `test/core/core_test.dart` – formatting (FCFA, DD/MM/YYYY), pagination, API errors,
  HTTP client (bearer token, 401 → session expiry).
- `test/features/models_test.dart` – model parsing / serialisation from the contract examples.
- `test/features/repositories_test.dart` – API repositories (queries, offline cache
  fallback), auth controller (remember me, logout), mock repositories.
- Widget tests: `login_screen_test.dart`, `student_profile_screen_test.dart`,
  `import_preview_screen_test.dart`.

## Architecture

Riverpod (state / DI), go_router (navigation + role guards), dio (HTTP),
flutter_secure_storage (JWT), shared_preferences (offline cache + preferences).

```
lib/
  main.dart                 restores the session, starts the app
  app/                      app shell: MaterialApp, router, routes + guards, scaffold/drawer
  core/
    auth/                   AdminUser, roles → permissions, Session (token, expiry)
    config/                 AppConfig (ENV, BASE_URL, USE_MOCK)
    network/                ApiClient (dio), ApiException, Paginated
    storage/                secure token storage, offline cache, preferences
    l10n/                   English / French strings
    mock/                   in-memory fake backend for mock mode
    widgets/                loading/empty/error views, paged list, dialogs, form fields
    utils/                  FCFA/date formatting, JSON helpers, save/share files
  features/<feature>/
    data/                   models (fromJson/toJson) + API and mock repositories
    domain/                 repository interface
    presentation/           screens, providers
```

| # | Feature | Folder | Roles |
|---|---|---|---|
| 1 | Login, logout, session expiry | `features/auth` | all |
| 2 | Dashboard (offline cache) | `features/dashboard` | all |
| 3–5 | Students list, profile, add/edit | `features/students` | read: all · write: super admin · payments: super admin, finance |
| 6 | Excel imports + preview + history + templates | `features/imports` | super admin (students), super admin + finance (payments) |
| 7 | Fee plans + grace period | `features/fee_plans` | super admin, finance |
| 8 | Disable lost card, card registration | `features/cards` | super admin |
| 9 | Courses, lecturers, groups, delegates | `features/academics` | super admin, academic |
| 10 | Attendance sessions, lecturer absences | `features/attendance` | super admin, academic |
| 11 | Devices: register, assign, mode, keys, sync | `features/devices` | super admin (academic: mode + sync) |
| 12 | Exams, scans, overrides, exam-morning sync | `features/exams` | create: super admin, academic · override: super admin, finance |
| 13 | Alerts | `features/alerts` | all |
| 14 | Reports (server-generated Excel/PDF) | `features/reports` | fees: finance · attendance/exams: academic · all: super admin |
| 15 | Settings (profile, password, language, theme) | `features/settings` | all |

Levels and specialities lookups live in `features/reference`.
Screens and actions a role cannot use are hidden (drawer, buttons, route guards);
the server stays the authority and answers `403` otherwise.

### Behaviour notes

- **Session**: JWT expiry (8 h) or any `401` logs the user out and the login screen
  shows "session expired". "Remember me" keeps the token in secure storage across
  restarts; otherwise it only lives in memory.
- **Offline**: an offline banner is shown; the last loaded dashboard and student list
  are cached for read-only viewing (with "offline copy saved on …").
- **Sensitive actions** ask for confirmation: disabling a card, exam overrides (reason
  required, then the exam device is asked to sync), revoking / regenerating a device
  key, switching device mode. A new or regenerated device API key is shown once.
- **Formats**: money `150 000 FCFA`, dates `DD/MM/YYYY`.

## API

The app follows the provided *School Management System – API Contract (v1)*.
Points where the contract leaves the response open are handled defensively:
list endpoints accept either the pagination envelope or a plain array, and
create/update calls without a documented response body (courses, lecturers, groups,
fee plans, devices) reload the list instead of reading the response.
