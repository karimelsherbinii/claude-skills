# Store listing: pull → edit as files → validate → push

The listing (name, descriptions, keywords, screenshots, graphics) is kept as files in `<repo>/store/`, so a change is a diff the user can review. The scripts never upload a binary, never submit for review and never change release notes of a live release.

## Pull what is live

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/listing_pull.sh" <repo> --android PKG --ios BUNDLE
```

```
store/android/<locale>/title.txt               30 chars
store/android/<locale>/short_description.txt   80
store/android/<locale>/full_description.txt    4000
store/android/<locale>/video.txt               YouTube URL or empty
store/android/<locale>/images/                 icon, featureGraphic, phoneScreenshots/ ...
store/ios/metadata/<locale>/name.txt           30
store/ios/metadata/<locale>/subtitle.txt       30
store/ios/metadata/<locale>/keywords.txt       100, comma separated, no spaces after commas
store/ios/metadata/<locale>/promotional_text.txt 170 (changes without a new version)
store/ios/metadata/<locale>/description.txt    4000 (changes need a version in "Prepare for Submission")
store/ios/metadata/<locale>/release_notes.txt  "What's New" of the version being prepared
store/ios/metadata/<locale>/{support_url,marketing_url,privacy_url}.txt
store/ios/metadata/review_information/         demo login + contact for App Review — gitignored, never commit
store/ios/screenshots/<locale>/
```

- An existing pull is never overwritten. Pass `--force` to move it aside as `.bak-<time>`.
- A new app with no listing yet: create the folders and files by hand in this layout. Copy the locale folder names from the store's codes (Play `ar`, `en-US`; Apple `ar-SA`, `en-US`).

## Write and edit

- Writing new copy is a writing job. Use the `aso` skill (keywords, competitors) if it is installed.
- Write in each language natively. Do not translate word for word.
- Hard limits are in the tree above. `listing_push.sh` refuses any file over its limit.
- Apple keywords: do not repeat words already in the name or subtitle (Apple indexes those already), use no competitor brand names, and use singular forms.
- Play full description: plain text with line breaks. No keyword stuffing; Google rejects it.
- Show the user a before/after of every changed field before pushing. Run `git diff store/` if the folder is committed.

## Validate, then push

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/listing_push.sh" <repo> --android PKG --ios BUNDLE --what text --validate
bash "${CLAUDE_SKILL_DIR}/scripts/listing_push.sh" <repo> --android PKG --ios BUNDLE --what text --confirmed
```

- `--what` is `text`, `images` or `all`.
- `--validate`:
  - Runs the local length and image-size checks.
  - Runs Play `validate_only`: Google checks the whole edit and saves nothing.
  - Apple has no dry run, so iOS is checked locally only.
- `--confirmed` publishes. Use it only after the user said yes in chat to the summary: which app, which store, which locales, which fields or how many images.
- `--app-version X.Y.Z`: Apple only. Use it when there is no version in "Prepare for Submission" yet; it creates that version. This is a version name, so ask the user for it. Never invent one.

After the push:

- Play: some accounts have "managed publishing" or need changes sent for review by hand. The script says so (INFO). Then the user, or you with their OK in their browser, opens Play Console > Publishing overview > Send changes for review.
- Apple:
  - Text and screenshots saved to an editable version go live only when that version is submitted with a build.
  - `promotional_text` is the exception: it goes live at once.
  - Submitting for review is a separate step the user must ask for.

## Forms the API cannot fill

These have no API (or fastlane gives none). Fill them in the user's own browser (Claude in Chrome), with the user's OK for each form. Read the answers from the app's code, show the user the proposed answers, and submit only after a yes.

| Store | Form | Where | What decides the answers |
|---|---|---|---|
| Play | Data safety | App content > Data safety | SDKs in `pubspec.yaml`/`build.gradle` (Firebase Analytics/Crashlytics, ads, maps, payments), what the API collects (account, phone, email, location), whether data is encrypted in transit (HTTPS: yes), whether the user can request deletion |
| Play | Content rating | App content > Content rating | IARC questionnaire: violence, user-generated content, chat between users, sharing location, purchases |
| Play | Target audience | App content > Target audience | ages. Under 13 brings the Families policy into play |
| Play | Ads, App access | App content | does the app show ads; a demo login for reviewers if content is behind sign-in |
| Play | Privacy policy | App content > Privacy policy | a live URL |
| Apple | App Privacy | App Store Connect > App Privacy | the same facts as Data safety, in Apple's categories (Contact Info, Identifiers, Usage Data, Diagnostics ...), linked or not linked to the user, used for tracking or not |
| Apple | Age rating | App Information > Age Rating | questionnaire like IARC |
| Apple | App Review info | the version page | demo account, notes, contact. Kept in `store/ios/metadata/review_information/` (gitignored) |
| Apple | Export compliance | per build | `ITSAppUsesNonExemptEncryption=false` in Info.plist when the app only uses HTTPS/standard encryption |

Rules for these forms:

- Base every answer on evidence from the code: the dependency, the API call, the permission in the manifest or Info.plist. Never answer "no data collected" to make the form shorter. A wrong declaration gets the app removed.
- When the code does not tell (what the backend stores, retention, deletion), ask the user.
- Never accept new terms or agreements in the console for the user. They do that themselves.
