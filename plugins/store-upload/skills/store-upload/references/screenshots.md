# Store screenshots: capture → frame → check → push

Everything lives in `<repo>/store/` so it can be committed, reviewed and re-run:

```
store/
  raw/<ios|android>/<locale|default>/<Device_Name>/NN_screen.png   captures (no text, no frame)
  screens.json                                                    headlines, colors, targets
  ios/screenshots/<apple-locale>/NN_screen_iphone69.png           framed, App Store
  android/<play-locale>/images/phoneScreenshots/NN_screen.png     framed, Play
  android/<play-locale>/images/featureGraphic.png                 1024x500
```

Names are `NN_screen` (`01_home`, `02_library`): NN is the order in the store.

## 1. Capture

Pick one route. Both write the same raw folders.

**Manual (any app, no code change).** Run the app on the device, go to each screen, snap it:

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/screenshot_snap.sh" <repo> --platform ios --boot      # boots the biggest iPhone
flutter run -d "<device name>"                                                          # in the repo
bash "${CLAUDE_SKILL_DIR}/scripts/screenshot_snap.sh" <repo> --platform ios --name 01_home --locale ar
bash "${CLAUDE_SKILL_DIR}/scripts/screenshot_snap.sh" <repo> --platform android --name 01_home --locale ar
```

The status bar is set to 9:41 with full battery and signal (Android: demo mode). `--no-clean-bar` keeps it real.
To get each language, switch the app's language (or the device language) and snap again with `--locale`.

**Automatic (Flutter, repeatable).** A test drives the app and takes the shots:

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/screenshot_auto.sh" <repo> --install     # adds the two templates + integration_test
# edit integration_test/screenshots_test.dart: the STEPS (tap by Key, then shot(tester, 'NN_x'))
bash "${CLAUDE_SKILL_DIR}/scripts/screenshot_auto.sh" <repo> --device "<device name>" --locale ar
```

- Show the user the STEPS you wrote before the first run. Use Keys rather than visible text, because text changes per language.
- The test gets `--dart-define=SHOT_LOCALE=<locale>`. If the app can start in a given language from that value, use it. Otherwise switch the language inside the STEPS.
- Fake data: the screens should show realistic, non-personal content. If the app needs a login, use the project's demo/test account from its seed or example config, never the user's real one. If there is none, ask.
- The templates are committed with the app (`integration_test/`, `test_driver/`), so the next release reruns them unchanged.

Devices that give the right size directly:

- iOS: an iPhone 6.9" simulator (iPhone 16/17 Pro Max, 1320x2868). For apps with iPad support, add an iPad 13" simulator (2064x2752).
- Create a missing simulator with `xcrun simctl create "Store iPhone 6.9" <device-type> <runtime>`. List the options with `xcrun simctl list devicetypes runtimes`.
- Android: any phone emulator. The frame resizes the capture to 1080x1920.

## 2. Frame with Screenshot Studio (MCP)

The framing is done by [ICoreSoft Screenshot Studio](https://icoresoft.org/apps/screenshot-studio). The plugin's `screenshot-studio` MCP server opens it in a headless Chrome, sends it the captures and headlines, and writes the results into the store folders. The templates and export pipeline are the same as on the site, so the user can open the site and get the same look by hand.

| Tool | Use |
|---|---|
| `studio_describe` | List the templates (id, screenshots needed, variants), presets (store sizes) and frame styles. Call it first. |
| `studio_preview` | Render one slide from image files to a path. Use it to try templates, colors and RTL before committing to a config. |
| `studio_init` | Write a starter `<repo>/store/studio.json`. |
| `studio_render` | Render every screen × locale × preset from `store/raw` into `store/ios/screenshots/...` and `store/android/.../images/*Screenshots/`. `dry_run: true` shows the plan and the missing captures. `only` re-renders one screen. |

`store/studio.json`:

- `brand_color`.
- `style`:
  - `templateId`: from `studio_describe`.
  - `variant`: `"cycle"` (each screen takes the next variant, so the set is not monotonous) or a fixed `variantIndex`.
  - `background`: `{type: solid|gradient, value: css}`, or `{type: image, path: "store/bg.png"}`.
  - `textColor`, `deviceFrameStyle` (`none|light|dark|clay|glass`), `showNotch`.
- `locales`: map from the key used in the titles to `{play, apple, dir}`. Play and Apple use different codes: Arabic is `ar` on Play and `ar-SA` on Apple. Run `listing_pull.sh` once and copy the folder names it created.
- `presets`: `ios-iphone-69` (required for iPhone), `ios-ipad-13` (iPad apps), `android-phone`, `android-tablet-7`, `android-tablet-10`. Other iPhone sizes only if the user asks.
- `screens[]`: `{raw, title{locale}, subtitle{locale}}`. Optional per screen:
  - `templateId`, `variantIndex`, `background`.
  - `featureTexts{locale: [3 strings]}` for `feature-cards`.
  - `extra_raw: ["02_x", "03_y"]` for templates that need 2–3 captures (`side-by-side`, `multi-screen-journey`).

Headlines:

- One benefit per screen, at most about 6 words. Write in the user's voice, not as a feature list.
- Take the app's colors from its theme (`lib/**/app_colors*.dart`, `ThemeData`).
- Show the user the headlines in every language, and the template chosen, before rendering. They are store copy.
- Look at the result yourself: open one PNG per locale and check for clipped text and wrong direction.

Capture fallback: if a screen has no Android capture, the iPhone capture is used for Play, with a WARN. If a screen has no capture for a locale, the `default` locale's capture is used.

When the MCP says the site has no automation API, the deployed site predates it. Run `STUDIO_URL=http://localhost:<port>/apps/screenshot-studio` against a local Studio, or use the offline renderer below.

### Offline renderer and the Play feature graphic

`frame_screenshots.py` needs nothing but Chrome. It renders a simpler frame from `store/screens.json` (`--init` writes one), and it also makes the Play feature graphic (1024x500), which the Studio does not:

```bash
python3 "${CLAUDE_SKILL_DIR}/scripts/frame_screenshots.py" <repo> --init
python3 "${CLAUDE_SKILL_DIR}/scripts/frame_screenshots.py" <repo>
```

## 3. Check

```bash
python3 "${CLAUDE_SKILL_DIR}/scripts/check_images.py" <repo>/store
```

### Sizes

App Store (portrait, or the same swapped for landscape). One set per device class is enough: the store scales it down to smaller devices.

| Class | Accepted pixels | Required |
|---|---|---|
| iPhone 6.9" | 1320x2868, 1290x2796, 1260x2736 | yes (every iPhone app) |
| iPhone 6.5" | 1284x2778, 1242x2688 | only if 6.9" is missing |
| iPad 13" | 2064x2752, 2048x2732 | yes, if the app runs on iPad |

- Up to 10 screenshots per class and language.
- PNG or JPEG, RGB, no transparency.

Google Play:

| Asset | Rule |
|---|---|
| Phone screenshots | 2–8; each side 320–3840 px; long side ≤ 2× short side; ≤ 8 MB |
| Feature graphic | exactly 1024x500, required to publish |
| Icon | exactly 512x512, 32-bit PNG |
| 7"/10" tablet screenshots | optional; same rules, in `sevenInchScreenshots/`, `tenInchScreenshots/` |

## 4. Push

Screenshots go up with the listing. See [listing.md](listing.md):

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/listing_push.sh" <repo> --android PKG --ios BUNDLE --what images --validate
```

- `--what images` with `--confirmed` replaces the store's screenshots with the folder's content. On Play this uses `sync_image_upload`, so unchanged images are skipped. On Apple it uses `overwrite_screenshots`, so the old ones are deleted first.
- Before `--confirmed`, show the user which locales and how many files will replace what is live.
