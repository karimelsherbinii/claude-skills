# store-upload: ship Flutter apps to Google Play and the App Store from Claude Code

[![GitHub stars](https://img.shields.io/github/stars/karimelsherbinii/claude-skills?style=social)](https://github.com/karimelsherbinii/claude-skills/stargazers)

Upload a Flutter app from your Mac to **Google Play** and **App Store / TestFlight**, make **store screenshots**, and manage the **store listing**, all by asking Claude in plain English or Arabic. No dashboard, no CI, no clicking through consoles.

<p align="center">
  <img src="docs/images/pocketly-store-en-1.png" width="230" alt="English store screenshot of Pocketly">
  <img src="docs/images/pocketly-store-en-2.png" width="230" alt="Second English store screenshot of Pocketly">
  <img src="docs/images/pocketly-store-ar-1.png" width="230" alt="Arabic store screenshot of Pocketly">
</p>
<p align="center"><sub>Real store screenshots of Pocketly, made with this plugin: simulator capture → Screenshot Studio → store folders</sub></p>

---

## Why use it

| Task | Without it | With it |
|---|---|---|
| Android release | Look up the last build number, build, open Play Console, upload, pick a track | "upload to Play internal" → summary → "Upload?" → done |
| iOS release | Xcode → Archive → Organizer → Distribute, plus certificate trouble | "upload to TestFlight": builds, signs and uploads with your API key |
| "Version code already used" | Find out after the upload fails, rebuild, upload again | Asks both stores first and picks a number neither has used |
| Production release | Open the console and create a new release | "promote build 35 to production", no re-upload |
| Store screenshots | A designer, days of work, wrong sizes | Capture → headlines per language → Screenshot Studio → size check, in minutes |
| Listing text and keywords | Copy and paste from the console | Pulled into your repo as files, edited and reviewed as a diff, pushed with one command |
| Data safety / App Privacy | Guesswork | Answers drawn from the app's own code (packages and permissions), shown to you before anything is sent |
| New developer on the team | "Where are the keys? Which account?" | Installs the plugin, says "set up store uploads", and is walked through it |

**Safety:** nothing is uploaded, published or sent until Claude shows a summary and you say yes in the chat. Production asks twice. Secret keys are never printed and never committed.

---

## How it works

```mermaid
flowchart LR
    A["You: 'upload to TestFlight'"] --> B[Preflight<br/>app ids · signing · leaked secrets]
    B --> C[New build number<br/>asks both stores]
    C --> D[Signed build<br/>AAB / IPA]
    D --> E{Summary<br/>'Upload?'}
    E -- yes --> F[Upload<br/>Play / TestFlight]
    E -- no --> G[Nothing is sent]
    F --> H[pubspec updated<br/>and next step]
```

```mermaid
flowchart LR
    S1[Capture screens<br/>by hand or integration_test] --> S2[Headline per language<br/>shown to you]
    S2 --> S3[Screenshot Studio<br/>icoresoft.org via MCP]
    S3 --> S4[Size check<br/>against store rules]
    S4 --> S5{'Upload?'}
    S5 --> S6[Both stores]
```

---

## Install

You need a Mac with Flutter (iOS needs macOS, Android works anywhere) and Node 22+ for the screenshot MCP.

```bash
claude plugin marketplace add karimelsherbinii/claude-skills
```
```bash
claude plugin install store-upload@karim-skills
```

Restart Claude Code, then say:

> **set up store uploads** (or «جهزلي الجهاز للرفع»)

What happens:

1. Claude checks your machine for fastlane, Xcode, the Android SDK, Node and Chrome. Anything missing is listed, and installed only after you agree.
2. It creates one credentials profile per developer account in `~/.store-credentials/<profile>/`:
   - a Google Play service account JSON
   - an App Store Connect API key (`AuthKey_XXXX.p8`) with its key id and issuer id

   It explains how to create each one. **Never paste a key into the chat**: put the file in the folder it names.
3. Signing keystores for apps already on Play go in `~/.store-credentials/keystores/`.
4. It maps each app id to its profile, so later commands pick the right account automatically.

To check everything, say "test the keys on my app". You should see the latest build numbers from both stores.

---

## Daily use

Open Claude Code in your Flutter project and type:

| You want | Say |
|---|---|
| A build for testers on Android | "upload to Play internal" |
| A build on TestFlight | "upload to TestFlight" |
| Both | "upload to both stores" |
| Ship a tested build to everyone | "promote build 35 from internal to production" |
| Staged rollout | "promote it to production at 20%" |
| Store screenshots | "make store screenshots in English and Arabic" |
| Edit the description | "pull the store listing" → edit the files → "push the listing" |
| Understand a rejection | Paste the error: it knows most Play and Apple errors and their fixes |

### The confirmation gate

Nothing is sent until a summary like this appears and you reply:

```
App:       Pocketly  (com.icoresoft.pocketly)
Version:   1.0.16 (21)
Where:     Play track internal
Artifact:  build/app/outputs/bundle/release/app-release.aab (31 MB), signer SHA1 3A:…:9F
Account:   profile icoresoft
Upload?
```

---

## Store screenshots in detail

1. **Capture**
   - **By hand:** "run the app on the simulator", then on each screen "capture this screen as 01_home".
   - **Automatic:** "write a test that captures the screens". It writes an `integration_test` that taps through the app and captures each screen, and you can rerun it on every release.
2. **Headlines:** Claude suggests a short headline per screen in each language and shows them to you.
3. **Design:** it uses [ICoreSoft Screenshot Studio](https://icoresoft.org/apps/screenshot-studio) through the bundled `screenshot-studio` MCP server, with Studio's own templates (Hero, Feature Cards, Side by Side and more). Arabic lays out right to left correctly.
4. **Check:** every image is compared with the sizes the stores accept: iPhone 6.9" at 1320×2868, iPad 13", and Android phone and tablets.
5. **Upload:** only after you say yes.

<p align="center">
  <img src="docs/images/pocketly-raw-1.png" width="200" alt="Raw simulator capture">
  &nbsp;→&nbsp;
  <img src="docs/images/pocketly-store-en-1.png" width="200" alt="After design">
</p>
<p align="center"><sub>Before: raw simulator capture · After: ready for the store</sub></p>

The MCP server has four tools: `studio_describe` (templates and sizes), `studio_init` (writes `store/studio.json`), `studio_render` (every screen × language × size into the store folders) and `studio_preview` (try one slide). It needs no npm install: it drives Studio in headless Chrome.

---

## Updating

```bash
claude plugin marketplace update karim-skills
```
```bash
claude plugin update store-upload@karim-skills
```

## What's inside

```
.mcp.json                       screenshot-studio MCP server
mcp/screenshot-studio.mjs       zero-dependency Node, drives Studio in headless Chrome
skills/store-upload/
  SKILL.md                      the workflow Claude follows
  scripts/                      setup, preflight, build, upload, listing, screenshot scripts
  references/                   setup, credentials, errors, listing and screenshot guides
  assets/auto-capture/          integration_test templates for automatic captures
```

## FAQ

<details><summary>Will it upload a build number that was already used?</summary>
No. Before building it asks Play and TestFlight for the highest number and uses the next one. If a store does not answer, it tells you.
</details>

<details><summary>Apple rejected the version name (90186)?</summary>
That version name (for example 1.0.16) was already approved. It asks you for a new version name and builds again.
</details>

<details><summary>Can it release to production on its own?</summary>
No. You have to name production yourself, and it then asks again and says that the release reaches every user.
</details>

<details><summary>Does uploading a build change my store description?</summary>
No. Build uploads never touch the listing. The listing has its own command and its own confirmation.
</details>

<details><summary>Do I need the ICoreSoft site for screenshots?</summary>
The MCP uses the public Screenshot Studio page. Without a network connection the skill falls back to a local framing script.
</details>

---

If store-upload saved you a release headache, please ⭐ [star the repo](https://github.com/karimelsherbinii/claude-skills) so other Flutter developers can find it.
