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

## Release

`make phone` puts a release build on the connected phone; `make ios` and `make android` build for the stores. All three run the shared script in learnfromdata (`shared/release/`, see its README), which needs this repo checked out next to `learnfromdata`. Build-time keys live in `frontend/.dart_defines.json` (gitignored); `frontend/.dart_defines.json.example` lists them. Don't add per-app build or run scripts.
