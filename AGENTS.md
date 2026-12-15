# AGENTS.md

Guidance for AI agents and humans working in this repo. Keep this file short
and stable.

## Placeholders

While content is loading, always use a **pulsing in-place placeholder** that is
roughly the **same size and color** as the finished widget.

- Use `PulsePlaceholder` (`frontend/lib/shared/widgets/pulse_placeholder.dart`).
  Maps: `PulsePlaceholder.map()`. Images and cards: `PulsePlaceholder.image()`.
- Fill the slot. Do not use a spinner, a tiny centered icon, or a collapsed
  `SizedBox.shrink()` / empty `SizedBox.expand()`.
- Empty and error states after loading may stay static, still at the final size.

## Account

Sign-in, the Account tab and `DELETE /account*` follow the shared spec in `learnfromdata/shared/account/SPEC.md`. Firebase (project `cycletravels-lfd`) holds every credential; the `lfd_account` package does sign-in, linking, password and email changes. `frontend/lib/shared/services/account_service.dart` is its `AccountBackend` and only stores the app session in `AuthService`. Profiles are found by `firebase_uid`. Change behaviour in the spec and package first, not here.

- `POST /api/v1/auth/firebase`, `DELETE /api/v1/account/data`, `DELETE /api/v1/account` (`backend/app/api/v1/auth.py`, `account.py`, `app/services/account.py`).
- The backend needs `FIREBASE_SERVICE_ACCOUNT_JSON` (a service account key of `cycletravels-lfd`).
- The web app is the Ride Map in learnfromdata (`private/rides`, at `private.learnfromdata.ai/rides/`), signed in with the site's Google login: its nginx calls `POST /api/v1/site/session` with `SITE_GATEWAY_KEY` and the signed-in email and gets an app session for the profile with that email (a new one without a Firebase uid, which the phone app claims on sign-in with that email). Signed out it reads `GET /api/v1/example/*`: the travels of `EXAMPLE_PROFILE_ID`, read-only, with their photos (`app/services/example_map.py`). Photos reach the browser through `GET .../photos` (rides and travels, signed links: `app/services/ride_photos.py`).
- No profile photos: a rider's picture is one of the shared avatars (SPEC "Avatars"). `profiles.avatar` holds the id, `PUT /api/v1/profiles/{id}` `{avatar}` takes only a known one (422 otherwise), and every profile and author payload returns `resolve_avatar(...)`. The app draws it with `LfdAvatar`.

## App Check

Firebase App Check (`lfd_app_check`, `lfd-app-check`; learnfromdata `shared/app_check/SPEC.md`): the app sends `X-Firebase-AppCheck` on API calls (the `ApiClient`, `BaseApiService.authHeaders()`, the image upload); the API counts valid, missing and invalid tokens and logs them hourly (`App Check` in the Railway logs). Report mode only: `APP_CHECK_ENFORCE=1` on the API would reject uploads and the route preview without a token. The enforced and exempt paths are in `backend/app/main.py`.

## Analytics

Usage events in the app's own Postgres (`lfd_events`; `lfd_analytics`, `lfd-analytics`; learnfromdata `shared/analytics/SPEC.md`), shown on the shared admin's Analytics page. The app sends `app_open` (`frontend/lib/shared/services/app_analytics.dart`, off in debug builds) to `POST /api/v1/analytics/events`; the API records the steps that land there with `analytics.track` (`backend/app/core/analytics.py`): `signed_up`, `rides_uploaded`, `route_planned`, `route_uploaded`, `account_connected`, `story_created`. Props are small values only, never names or typed text. Deleted with the account; events older than 400 days go weekly (`analytics_prune`).

## Scheduled jobs

`backend/app/crons/crons.yaml` on the shared lfd-jobs scheduler (learnfromdata `shared/jobs/SPEC.md`). The Railway `cron` service runs the due jobs every 15 minutes (`python -m app.crons.scheduler`), recorded in `lfd_job_runs`, listed and editable on the admin's Ops page. One job now: `python -m app.crons.scheduler --job analytics_prune`.

## Writes need the rider

Every write endpoint takes the rider from the token (`get_current_profile`), never from a `profile_id` parameter, and only an item's owner may change or delete it (`app/core/ownership.py`). `tests/test_write_access.py` fails on a new write without it.

## Before a push

`make hooks` once per clone: every `git push` then checks file sizes and lint as CI runs them (`make prepush`; `make lint-fix` sorts the imports; learnfromdata `shared/ci/SPEC.md`). It does not run the tests: before pushing backend changes, run `cd backend && .venv/bin/python -m pytest tests/ -q` and push only when it passes.

## Release

`make release` tags what `main` holds on GitHub with the next version and build number and pushes the tag (nothing is committed; `version:` in `frontend/pubspec.yaml` is only a floor); the tag makes GitHub Actions build both apps and release them: Android to everyone at once, iOS submitted for review and released when approved. `make release beta` tags `development` and goes to TestFlight and Play internal testing only; `minor` and `major` pick the version part; `ios` or `android` releases to that store only. Write the "What's new" text in `store/release_notes.txt` before releasing. Work lands on `development`. Pushes to it never release by themselves, and never reach the backend users talk to: Railway's production environment deploys `main`, which `make promote` moves to `development` once its CI passed (`make promote status`: what's waiting; `make rollback SHA=<commit>`). Promote the backend before releasing an app that needs it. Railway's **staging** environment deploys `development` (https://cycletravels-staging.up.railway.app): its own empty Postgres, media on its own disk instead of the R2 bucket, Sentry environment `staging`. `make run-app` debugs against staging, `make run-app-prod` against production; `make phone` and `make release beta` (TestFlight, Play internal testing) build against staging too, so you and the testers try `development`; `make phone-prod`, `make release`, `make ios` and `make android` build against production. `make secrets` sets the release secrets on GitHub from files on this Mac.

`make phone` puts a release build of this checkout (against staging) on the connected phone, `make phone-prod` one of `main` (against production, what users have); `make ios` and `make android` build for the stores locally. All of it runs the shared module in learnfromdata (`shared/deploy/`, see its README), which needs this repo checked out next to `learnfromdata`. Build-time keys live in `frontend/.dart_defines.json` (gitignored); `frontend/.dart_defines.json.example` lists them. Don't add per-app build, run or release scripts.
