---
name: store-upload
description: "Ship Flutter apps from this Mac straight to Google Play and the App Store / TestFlight (no CI): first-run setup that installs what is missing, store credentials per developer account, preflight (app ids, signing, leaked secrets), a build number neither store has used, signed release builds, a confirmation gate, upload, promote a tested build to production, store screenshots (capture on simulator/emulator by hand or with integration_test, frame them with ICoreSoft Screenshot Studio through its MCP, check sizes), and the store listing (pull the live text and images as files, edit, validate, push; guide the Data safety / App Privacy / content rating forms). Use whenever the user wants to ship, publish, release, upload or promote an app build, make store screenshots, or change the store listing, or says: 'ارفع التطبيق', 'ارفع على جوجل بلاي', 'ارفع على ابل', 'ارفع على التست فلايت', 'نزّل نسخة جديدة', 'انقلها production', 'اعمل سكرين شوتس للمتجر', 'لقطات الشاشة', 'عدّل وصف المتجر', 'املى بيانات المتجر', 'جهزلي الجهاز للرفع', 'upload to Play', 'upload to TestFlight', 'store screenshots', 'store listing'. Also to debug a rejected upload (version code already used, debug-signed, wrong upload key, ITMS-xxxxx, 90186)."
metadata:
  version: "1.0.0"
  requires: "binary:flutter; binary:fastlane; binary:xcodebuild -version; binary:node"
---

# Store upload: build, ship, screenshots, listing

Every script is in `${CLAUDE_SKILL_DIR}/scripts/`. Call it as `bash "${CLAUDE_SKILL_DIR}/scripts/<name>.sh" ...` (Python ones with `python3`).

- Scripts print `OK / WARN / BLOCK / INFO / HINT / ASK` lines and never print a secret.
- `lib.sh` holds shared helpers. Never run it on its own.
- `--profile` is optional everywhere: it is read from `~/.store-credentials/apps.conf` (`<app id>=<profile>`), then from `DEFAULT_PROFILE`.

## Route the request

| The user wants | Do |
|---|---|
| First use on this Mac, or a script says a tool or profile is missing | [references/setup.md](references/setup.md): `setup.sh`, install only after a yes |
| A new developer account, key, keystore or store record | [references/credentials-setup.md](references/credentials-setup.md) |
| Ship a build | **Release** below |
| Move a tested build to production | **Promote** below |
| Store screenshots | [references/screenshots.md](references/screenshots.md) |
| Store text, images, Data safety / App Privacy / ratings | [references/listing.md](references/listing.md) |
| An error from a build or a store | `HINT:` lines first, then [references/errors.md](references/errors.md) |

## Release

1. **Preflight**: `preflight.sh <repo> [--platform android|ios|both]`. Fix every `BLOCK`. If a `WARN` says secrets are committed to git, tell the user plainly. Never rewrite history or delete files on your own.
2. **Which app, which account**:
   - If the app has flavors, ask which one is production (`--flavor production --target lib/main_production.dart`).
   - If no profile is mapped, ask which developer account owns the app, then add `<id>=<profile>` to `apps.conf`.
3. **Build number**: `next_build_number.sh <repo> --android <pkg> --ios <bundle>` and use its `NEXT`.
   - Keep pubspec's version name unless the user asks for a new one.
   - Apple refuses a name that is already approved on the App Store (90186). For iOS, ask first.
4. **Build**: `build_android.sh <repo> --build-number N [--build-name X] [--flavor F --target T]` and/or `build_ios.sh <repo> --build-number N [...]`.
   - Always make a fresh build. Never upload an artifact from an earlier run.
   - A debug-signed AAB is blocked.
5. **Confirmation gate** (below).
6. **Upload**: `upload_android.sh --aab A --package PKG --track T --confirmed` and/or `upload_ios.sh --ipa I --confirmed`.
7. **Finish**:
   - Set `version: X+N` in `pubspec.yaml` so the repo matches what shipped. Commit only if asked.
   - Tell the user what comes next:
     - Play testers get the build within minutes. A `draft` release must be rolled out once in Play Console.
     - TestFlight shows the build after Apple's processing (5–30 min).

## Promote

`upload_android.sh --promote-from internal|alpha|beta --version-code N --package PKG --track production [--rollout 0.2] --confirmed`

- This moves a build that is already tested, without uploading it again.
- iOS has no equivalent here: the user submits the TestFlight build for App Review in App Store Connect.

## Confirmation gate (never skipped)

Uploading, promoting and pushing a listing publish to an outside service. Each one needs the user's yes **in chat, for that exact summary**. Show:

```
App:       <name>  (<package / bundle id>)
Version:   <X> (<N>)              (listing: locales + fields / image count instead)
Where:     Play track <internal|alpha|beta|production>  /  TestFlight  /  store listing
Artifact:  <path> (<size>), signer SHA1 <…> (Android)
Account:   profile <P>
```

Ask "أرفع؟" in the user's language. Only after a yes, pass `--confirmed`.

- A yes covers that one summary. It does not cover the next app, platform, track or listing push.
- The default Android track is `internal`.
- `production` only when the user names it. Restate that it reaches real users and ask again.
- An app never published on Play only accepts `--status draft`.
- Submitting for review, and accepting any store agreement, is the user's job.

## Hard rules

- Never print, paste, `cat` or commit a secret (keystore, passwords, `.p8`, service-account JSON). Refer to them by path and presence only.
- Never create a new upload keystore for an app that is already on Play: every later update would be rejected. Search `$KEYSTORE_DIR` and the repo first. Make a new key only for an app never uploaded, and only after the user agrees.
- Release uploads never touch the listing: `supply` runs with every `skip_upload_*` flag. The listing changes only through `listing_push.sh`, behind the gate.
- A store that `next_build_number.sh` could not read (`UNKNOWN`) is not zero. Say so, and rely on the upload error as the backstop.
- Fill browser-only forms (Data safety, App Privacy, ratings) in the user's own browser, with answers taken from the code, and only after the user says yes.

## Screenshots in one breath

1. Capture: `screenshot_snap.sh` by hand, or `screenshot_auto.sh` (integration_test).
2. Write headlines per language and show them to the user.
3. Frame with the `screenshot-studio` MCP tools: `studio_describe`, `studio_preview`, `studio_init`, `studio_render`.
4. Check sizes: `check_images.py <repo>/store`.
5. Push: `listing_push.sh --what images --validate`, then `--confirmed` after a yes.

Details are in [screenshots.md](references/screenshots.md).

## References

- [setup.md](references/setup.md): first run, tools, the credentials layout, team packs.
- [credentials-setup.md](references/credentials-setup.md): Play service account, App Store Connect key, keystore, first store record.
- [screenshots.md](references/screenshots.md): capture, Studio MCP, sizes.
- [listing.md](references/listing.md): pull/edit/push, character limits, forms with no API.
- [errors.md](references/errors.md): build and store errors with their fixes.
- [evals.md](references/evals.md): run these before changing this file.
