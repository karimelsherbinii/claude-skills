# Errors — what the store or the build said, and what to do

Match on the exact text first. Each entry: the message, the cause, the fix. Entries marked
**(seen)** happened to us; the rest are what the vendor documents — confirm when met and
mark them.

## Contents
- Android build
- Google Play
- iOS build / signing
- App Store Connect

## Android build

| Message | Cause | Fix |
|---|---|---|
| `BLOCK: AAB is signed with the DEBUG key` (our check) | no `key.properties`, or `release` falls back to `signingConfigs.debug` | wire the keystore (credentials-setup §4) |
| `Keystore file '…' not found for signing config 'release'` | `storeFile` relative path resolved against `android/app/` | use an absolute `storeFile` path (in `$KEYSTORE_DIR`) |
| `Keystore was tampered with, or password was incorrect` | wrong `storePassword` | user fixes `key.properties` |
| `Cannot recover key` | wrong `keyPassword` or `keyAlias` | `keytool -list -keystore <jks>` (user types the password) shows the alias |
| `Execution failed for task ':app:minifyReleaseWithR8'` / missing classes | R8 rules | add the `-dontwarn` lines R8 prints to `android/app/proguard-rules.pro` |

## Google Play

| Message | Cause | Fix |
|---|---|---|
| `Version code N has already been used` **(seen)** | build number reused | `next_build_number.sh`, rebuild |
| `Only releases with status draft may be created on draft app` | app never published | `--status draft`; roll out once from the console |
| `Package not found: <pkg>` | no such app in this Play account, or wrong profile | create the app / pick the right profile |
| `The caller does not have permission` / 403 | service account not invited or no release permission | credentials-setup §2 step 3 |
| `You uploaded an APK or Android App Bundle that is signed with the wrong key` | upload key ≠ the one Play registered | compare signer SHA1 (build_android.sh) with Play Console → App signing → Upload key certificate; use the right keystore or request an upload key reset |
| `Invalid package name: --track` **(seen, CI)** | empty package arg made fastlane eat the next flag | always pass `--package` (the script refuses empty) |
| Target API level warning / rejection | `targetSdk` below Play's yearly minimum | raise `targetSdkVersion` in `build.gradle`, rebuild |

## iOS build / signing

| Message | Cause | Fix |
|---|---|---|
| `No Accounts` / `No signing certificate "iOS Distribution" found` | API key role cannot create certificates, or none in keychain | Admin-role key (credentials-setup §3), or install the distribution certificate |
| `Cloud signing permission error` | key is not Admin | Admin key, or manual signing |
| `Provisioning profile doesn't include the … entitlement` | capability (Push, Sign in with Apple, Associated Domains) not enabled on the App ID | enable it under developer.apple.com → Identifiers, archive again |
| `archive build number is X, expected N` (our check) | Info.plist hardcodes `CFBundleVersion` | set it to `$(FLUTTER_BUILD_NUMBER)` and `CFBundleShortVersionString` to `$(FLUTTER_BUILD_NAME)` |
| Pod errors / `Unable to find a specification` | stale CocoaPods | `cd ios && pod repo update && pod install` |
| `xcodebuild failed to load a required plug-in … run 'xcodebuild -runFirstLaunch'` **(seen)** | Xcode was updated and its first-launch setup never ran | `xcodebuild -runFirstLaunch`, confirm with `xcodebuild -checkFirstLaunchStatus` (exit 0); simulator-service warnings during it are harmless for an archive |
| `You have not agreed to the Xcode license agreements` **(seen)** | Xcode updated | the user runs `sudo xcodebuild -license accept` (needs their password) |
| `error: the following command failed with exit code 0 but produced no further output` **(seen)** | compiler noise printed under `-quiet` | not a failure — trust the exit code and the `IPA=` line |

## App Store Connect

| Message | Cause | Fix |
|---|---|---|
| `No suitable application records were found` | no app record for this bundle id | credentials-setup §5 |
| `The bundle version must be higher than the previously uploaded version` / `ITMS-90189` / `ITMS-4238` | build number reused | `next_build_number.sh`, rebuild |
| `Invalid Pre-Release Train … '1.0.16' is closed` (90186) + `CFBundleShortVersionString … must contain a higher version than … previously approved` (90062) **(seen)** | that version NAME is already approved/live on the App Store; Play accepts the same name, Apple does not | ask the user for the new version name (e.g. 1.0.17), rebuild with `--build-name`; nothing was uploaded (validation stops it) |
| `Unable to authenticate` / 401 | wrong key id / issuer, revoked key, or `.p8` not named `AuthKey_<KEYID>.p8` | check profile.env and the key's status |
| `ITMS-90683: Missing purpose string` | a `NS…UsageDescription` missing (often from a plugin) | add the named key to Info.plist with a real sentence |
| `ITMS-90717: Invalid App Store Icon` | 1024 icon has alpha | regenerate without transparency (`flutter_launcher_icons` `remove_alpha_ios: true`) |
| `ITMS-91053: Missing API declaration` (email after processing) | privacy manifest lacks a required-reason API | add `PrivacyInfo.xcprivacy` entries (or update the plugin that uses the API) |
| Build stuck "Missing Compliance" in TestFlight | export-compliance not declared | answer in App Store Connect, or `ITSAppUsesNonExemptEncryption` (credentials-setup §5) |

Upload succeeded but nothing in TestFlight after an hour → check the email of the account
holder: processing rejections arrive by email, not through altool.
