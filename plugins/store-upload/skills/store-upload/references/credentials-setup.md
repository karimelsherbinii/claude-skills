# Credentials setup — once per developer account, once per app

Secrets never pass through chat. The user downloads files and types passwords; the agent
moves files into place, sets permissions, and checks presence — it never opens them.

## Contents
1. Profile layout
2. Google Play service account (one per Play developer account)
3. App Store Connect API key (one per Apple team)
4. Android upload keystore (one per app)
5. The app's first record in each store

## 1. Profile layout

A profile = one developer account (ours, or a client's). Many apps share it.

```
~/.store-credentials/                 chmod 700
├── apps.conf                         one line per app:  com.acme.shop=acme
└── <profile>/                        chmod 700, one per developer account, e.g. acme, <client>
    ├── profile.env                   chmod 600
    ├── play-service-account.json     chmod 600
    └── AuthKey_<KEYID>.p8            chmod 600 — the name must stay exactly this
```

`profile.env` (paths and ids only — no passwords):

```bash
PLAY_JSON_KEY="$HOME/.store-credentials/<profile>/play-service-account.json"
ASC_KEY_ID="<10-char key id>"
ASC_ISSUER_ID="<uuid from the API keys page>"
ASC_KEY_PATH="$HOME/.store-credentials/<profile>/AuthKey_<KEYID>.p8"
APPLE_TEAM_ID="<10-char team id>"
```

A profile may hold only the Play half or only the Apple half; `preflight.sh --platform`
checks only what that platform needs. After creating one, run `preflight.sh` again.

## 2. Google Play service account

The user does these in the browser (guide them step by step):

1. Google Cloud Console → pick or create a project → **APIs & Services → Library** →
   enable **Google Play Android Developer API**.
2. **IAM & Admin → Service Accounts → Create service account** (no project roles needed) →
   open it → **Keys → Add key → JSON** → the file downloads.
3. Play Console → **Users and permissions → Invite new users** → the service account's
   email → **Account permissions**: View app information, Manage testing track releases
   (and Release to production only if the user wants production uploads from here). App
   permissions can stay empty. (Account level is what works for us; per-app also works but
   must be repeated for every app.)
4. Move the JSON: `mv ~/Downloads/<file>.json ~/.store-credentials/<profile>/play-service-account.json && chmod 600 …`

A 403 right after inviting usually means the invite has not propagated yet or was sent
with no permissions — re-check the user's row in Play Console before anything else.

## 3. App Store Connect API key

1. App Store Connect → **Users and Access → Integrations → App Store Connect API → Team Keys → +**.
   Role **Admin** if `build_ios.sh` must create signing certificates/profiles itself
   (cloud-managed signing); **App Manager** is enough for upload only, when a distribution
   certificate already exists in this Mac's keychain.
2. Download the `.p8` (Apple allows it **once**). Note the **Key ID** (its row) and the
   **Issuer ID** (top of the page).
3. `mv ~/Downloads/AuthKey_<KEYID>.p8 ~/.store-credentials/<profile>/ && chmod 600 …`
4. Team ID: developer.apple.com → Account → Membership details.

## 4. Android upload keystore

Keystores live in `$KEYSTORE_DIR/<app>-keystore.jks`. `KEYSTORE_DIR` is set in
`~/.store-credentials/config.env` (a team pack sets it to the team's folder) and defaults to
`~/.store-credentials/keystores`. **Search there first** (`ls "$KEYSTORE_DIR" | grep -i <app>`),
then the repo (`find <repo> -name '*.jks' -o -name '*.keystore'`) and ask the user. An app
already on Play must keep its key.

Wire it with `android/key.properties` (create it with placeholders; the user types the two
passwords into the file themselves):

```properties
storePassword=<user fills>
keyPassword=<user fills>
keyAlias=upload
storeFile=<absolute path of $KEYSTORE_DIR>/<app>-keystore.jks
```

Make sure `.gitignore` has `android/key.properties`, `*.jks`, `*.keystore`.

`android/app/build.gradle.kts` (Groovy is the same with `def` and `'…'`):

```kotlin
import java.util.Properties
import java.io.FileInputStream

val keystoreProperties = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) load(FileInputStream(f))
}
android {
    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String?
            keyPassword = keystoreProperties["keyPassword"] as String?
            storeFile = (keystoreProperties["storeFile"] as String?)?.let { file(it) }
            storePassword = keystoreProperties["storePassword"] as String?
        }
    }
    buildTypes { release { signingConfig = signingConfigs.getByName("release") } }
}
```

A relative `storeFile` resolves against `android/app/`.

**New keystore** (app never uploaded, user agreed) — the user runs it, so the password is
typed only into keytool:

```bash
keytool -genkey -v -keystore "$KEYSTORE_DIR/<app>-keystore.jks" -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Play App Signing keeps the real signing key; this is only the upload key. If it is lost:
Play Console → Setup → App signing → Request upload key reset.

## 5. The app's first record in each store

Neither API creates an app; the user does it once:

- **Play Console → Create app** (name, default language, app/game, free/paid,
  declarations). The first API upload then works, but only with `--status draft` until a
  release has been rolled out once from the console. Testers for the internal track are
  added under Testing → Internal testing.
- **App Store Connect → Apps → + → New App** (iOS, name, language, bundle id, SKU). The
  bundle id must exist under developer.apple.com → Identifiers (automatic signing with the
  Admin key registers it on the first archive). Without the app record, altool answers
  "No suitable application records were found".
- Export compliance: if the app uses only standard HTTPS, the user may add
  `ITSAppUsesNonExemptEncryption = NO` to `ios/Runner/Info.plist` — it is the user's
  legal declaration, so ask; never add it silently.
