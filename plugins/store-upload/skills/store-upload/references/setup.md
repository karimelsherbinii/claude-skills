# First run on a machine

Run this the first time the skill is used on a Mac, when a script says a tool is missing, or when the user asks "جهزلي الجهاز / setup".

## 1. Tools

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/setup.sh" [--platform android|ios|both]
```

It checks:

- Homebrew, Flutter, fastlane, jq, python3.
- Node 22+ (Screenshot Studio MCP) and Chrome.
- JDK/keytool, the Android SDK and adb.
- Xcode: license, first launch, simulators, CocoaPods.
- `~/.store-credentials`.

Each problem prints a `FIX:` line, and missing Homebrew packages print an `ASK:` line.

- When there is an `ASK:` line, show the user the list and ask. On a yes, run `setup.sh --install`, which runs `brew install` for that list only.
- The script never installs Homebrew, Xcode, Flutter or Android Studio. These need the user: a password, the App Store, a licence. Give them the `FIX:` line to run themselves.
- `xcodebuild -license accept` and `xcodebuild -runFirstLaunch` need sudo. The user runs them.
- Run `setup.sh` again until it prints `READY`.

## 2. Credentials: one profile per developer account

```
~/.store-credentials/                  chmod 700
├── config.env                         optional: KEYSTORE_DIR, DEFAULT_PROFILE
├── apps.conf                          <applicationId or bundle id>=<profile>, one per line
├── keystores/                         default KEYSTORE_DIR
└── <profile>/                         chmod 700
    ├── profile.env                    PLAY_JSON_KEY, ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH, APPLE_TEAM_ID
    ├── play-service-account.json      chmod 600
    └── AuthKey_<KEYID>.p8             chmod 600
```

- A profile is one Google Play developer account plus its matching App Store Connect team. Either half may be missing; `setup.sh` reports what each profile can do.
- One Play service account can be invited to several Play developer accounts. If a company has several Play accounts, one profile with one key is enough.
- To create the keys, follow [credentials-setup.md](credentials-setup.md). It covers the Google Cloud project, the service account, the Play Console invite with the right permissions, and the App Store Connect API key. The browser steps can be done in the user's own Chrome, with their OK for each one.
- If the user received key files from a teammate:
  1. Put them in `~/.store-credentials/<profile>/` with `chmod 600`.
  2. Write `profile.env`.
  3. Run `setup.sh` to confirm the profile is complete.
  Never paste keys into chat.

## 3. Team pack

A team can ship its own small plugin that runs once and writes:

- `config.env`: `KEYSTORE_DIR` pointing at the team's keystore folder, and `DEFAULT_PROFILE`.
- `apps.conf`: every team app mapped to the team profile.
- A `profile.env` template with the team's Key ID, Issuer ID and Team ID. These are not secrets.

The secret files (the service-account JSON, the `.p8`, the keystores) never go in a repo. A team lead hands them over through a password manager, and each member drops them into `~/.store-credentials/<profile>/`.

## 4. Check

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/setup.sh"
bash "${CLAUDE_SKILL_DIR}/scripts/next_build_number.sh" <repo> --android <pkg> --ios <bundle>
```

The second command reads both stores. If it prints real numbers, the keys work. If a store reads `UNKNOWN`, the key or its permissions are wrong; see [errors.md](errors.md).
