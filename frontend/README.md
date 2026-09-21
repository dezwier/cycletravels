# Cycle Travels

Flutter client for Cycle Travels. The map uses **Mapbox Standard** with floating
leather chrome (profile HUD, community, Routes / Travels / Guides). There is no
GPS / location tracking.

## Mapbox

| Token | Purpose |
| --- | --- |
| Public `pk.*` | Runtime map loads (`MAPBOX_ACCESS_TOKEN`) |
| Secret `sk.*` with **Downloads:Read** | Download native SDK binaries |

### 1. Public token (runtime)

Tokens live in gitignored [`.dart_defines.json`](.dart_defines.json). Copy
[`.dart_defines.json.example`](.dart_defines.json.example) and add your public
token (the same Mesozoica `pk.*` token works if that Mapbox account allows
another app).

```bash
cd frontend
./run.sh
# or
flutter run --dart-define-from-file=.dart_defines.json
```

`.dart_defines.json` shape:

```json
{
  "MAPBOX_ACCESS_TOKEN": "pk.your_public_token"
}
```

Cursor / VS Code: copy [`.vscode/launch.json.example`](.vscode/launch.json.example)
→ `.vscode/launch.json` (gitignored) and use F5.

### 2. Secret downloads token (build)

**iOS** — add to `~/.netrc` (chmod 600):

```
machine api.mapbox.com
  login mapbox
  password sk.your_secret_downloads_token
```

**Android** — set env or `~/.gradle/gradle.properties`:

```properties
SDK_REGISTRY_TOKEN=sk.your_secret_downloads_token
```

(`MAPBOX_DOWNLOADS_TOKEN` is accepted as an alias.)
