# Smart Tourism App

A Flutter travel planner, tourist marketplace and artist workspace with a FastAPI backend. The itinerary uses the same **48 curated attractions** across India. Suggestions, budget choices and matching work with the local catalogue. No new attraction source, Google Maps key, payment provider or billing setup is required.

- **Tourists:** search supported places, prioritize interests, save trips, open route overviews, browse listings and follow booking status.
- **Artists:** manage listings and assigned requests. **Simulate payment** is a labelled demo, not a transaction. It unlocks controls only for the signed-in artist on that device and never creates a paid receipt.
- **Admins:** review activity, bookings and feedback. Public registration never grants admin rights.
- **Maps:** OpenStreetMap only. The line connects stops in order; it is not a driving route. Photos are optional and use a bounded thumbnail on the listing; existing HTTPS images remain readable.

## Local setup

Use a recent stable Flutter SDK that supports the Dart version in `pubspec.yaml`, and Python 3.11 or 3.12. A live Firebase account is **not** required for the test suites.

### 1. Start the local planner

From `backend/`:

```bash
python -m venv .venv
# Activate .venv (PowerShell: .\.venv\Scripts\Activate.ps1; macOS/Linux: source .venv/bin/activate)
python -m pip install -r requirements.txt
python -m uvicorn app.main:app --host 127.0.0.1 --port 7860
```

The API health check is at `http://127.0.0.1:7860/`, and the OpenAPI docs are at `http://127.0.0.1:7860/docs`. For local development the API needs no analytics, catalogue, AI, Qdrant or Redis credentials. It generates an ephemeral signing key and uses process-local session revocations when a shared Redis store is not configured, so restarting it also signs out API sessions.

### 2. Run Flutter

From the repository root:

```bash
flutter pub get --enforce-lockfile
flutter run -d chrome --dart-define=BACKEND_URL=http://127.0.0.1:7860
```

For Android on the same computer, use `adb reverse tcp:7860 tcp:7860` before the run (or use your emulator's documented host address and keep the test server bound to an appropriate interface). The default development backend is localhost; a release build requires an explicit HTTPS `BACKEND_URL`. Do not put API keys or private tokens in dart-defines.

Flutter authenticates against the configured Firebase project. Use your authorized test account/project if you want a real login; backend `FIREBASE_PROJECT_ID` and Flutter Firebase options must agree. Local app tests inject fixture users, messages and lists, rather than writing to the real project. Production that accepts real user data still requires separately reviewed deployed Firestore access rules and environment settings. Never deploy demo permissions.

### 3. Verify without editing real data

From `backend/`:

```bash
python -m pip install -r requirements-dev.txt
python -m pytest -q
python -m scripts.export_flutter_catalogue --check
python -m scripts.seed_qdrant --dry-run
```

From the repository root:

```bash
flutter analyze
flutter test --no-pub
flutter build web --no-web-resources-cdn --dart-define=BACKEND_URL=https://backend.invalid
```

The last command only checks compilation with an intentionally invalid backend address; it is not a functional deployment. To check the main flow on a configured target: sign in with a test user, search **Kerala** for three days at **Budget**, and look for the four Kerala stops with a ₹2,300 estimated total. Open the map, clear the destination, try a budget or interest change, and confirm no unrelated old result appears. Try a no-match destination and a stop price with paise. Test role screens with separate synthetic or approved test users, never production data.

For Android app distribution, supply separate authorized signing credentials. Do not commit keystores, do not sign releases with debug keys, and do not distribute an unsigned artifact. Local debug builds do not need release signing. A build on one platform does not validate all devices.

## Optional backend settings

`backend/.env.example` documents the available toggles. Leave both cloud toggles off for free local use.

- `SMART_TOURISM_CLOUD_RANKING=1` explicitly enables optional ranking services when configured. They can reorder eligible records, not add places or set prices.
- `SMART_TOURISM_CHECK_AVAILABILITY=1` permits optional read-only vendor slot lookups with authorized credentials. Without a confirmed slot, the planner says availability was not verified; it never makes reservations or writes vendor inventory.
- The seed command defaults to a **dry run**. Do not use `--apply` for local app setup or tests. It needs separate authorization and creates only a new collection; it refuses an existing destination collection.
- In a separately approved production environment, set `ENV=production`, a random `JWT_SECRET_KEY` of at least 32 bytes, shared `REDIS_URL`, the right `FIREBASE_PROJECT_ID`, and explicit HTTPS `WEB_ORIGINS` for the browser app. Use a free or self-hosted configuration within its limits; do not turn on billing.
