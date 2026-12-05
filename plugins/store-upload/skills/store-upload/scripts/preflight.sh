#!/usr/bin/env bash
# preflight.sh <repo> [--profile NAME] [--platform android|ios|both]
# Read-only. Reports what the app is, what is missing, and what blocks an upload.
# Lines start with OK / WARN / BLOCK / INFO so the caller can act on them.
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"; source "$HERE/lib.sh"

REPO="${1:-.}"; shift || true
PROFILE=""; PLATFORM="both"
while [ $# -gt 0 ]; do case "$1" in
  --profile) PROFILE="$2"; shift 2;;
  --platform) PLATFORM="$2"; shift 2;;
  *) echo "unknown arg $1"; exit 1;; esac; done
REPO="$(cd "$REPO" && pwd)" || exit 1
[ -f "$REPO/pubspec.yaml" ] || die "$REPO has no pubspec.yaml — not a Flutter app"

blocks=0; b() { echo "BLOCK: $*"; blocks=$((blocks+1)); }

echo "== App"
echo "INFO: repo=$REPO"
echo "INFO: name=$(sed -n 's/^name:[[:space:]]*//p' "$REPO/pubspec.yaml" | head -1)"
echo "INFO: pubspec version=$(pubspec_version "$REPO")"
AIDS=$(android_ids "$REPO" | tr '\n' ' '); IIDS=$(ios_ids "$REPO" | tr '\n' ' ')
echo "INFO: android applicationId(s)=${AIDS:-none}"
echo "INFO: ios bundle id(s)=${IIDS:-none}"
g=$(gradle_file "$REPO")
grep -qE 'flavorDimensions|productFlavors' "$g" 2>/dev/null && warn "app has Android flavors — pick --flavor and the matching --target (lib/main_<flavor>.dart?)"
ls "$REPO"/lib/main_*.dart >/dev/null 2>&1 && echo "INFO: entry points: $(cd "$REPO" && ls lib/main*.dart | tr '\n' ' ')"
case "$AIDS$IIDS" in *com.example*) b "applicationId/bundle id still com.example.* — stores reject it; set the real id first";; esac

echo "== Tools"
command -v flutter >/dev/null && ok "flutter $(flutter --version 2>/dev/null | head -1 | awk '{print $2}')" || b "flutter not on PATH"
if [ "$PLATFORM" != "ios" ]; then
  command -v keytool >/dev/null && ok "keytool" || b "keytool missing (install a JDK)"
  command -v fastlane >/dev/null && ok "fastlane" || b "fastlane missing — run: brew install fastlane"
fi
if [ "$PLATFORM" != "android" ]; then
  command -v xcodebuild >/dev/null && ok "$(xcodebuild -version 2>/dev/null | head -1)" || b "Xcode missing"
  command -v pod >/dev/null && ok "cocoapods" || warn "cocoapods missing — brew install cocoapods (needed if ios/Podfile exists)"
fi

echo "== Credentials profile"
if [ -z "$PROFILE" ]; then
  for id in $AIDS $IIDS; do p=$(profile_for "$id"); [ -n "$p" ] && { PROFILE="$p"; break; }; done
fi
if [ -z "$PROFILE" ]; then
  echo "INFO: no profile mapped for this app in $APPS_CONF"
  echo "INFO: existing profiles: $(ls -d "$CRED_ROOT"/*/ 2>/dev/null | xargs -n1 basename 2>/dev/null | tr '\n' ' ')"
  b "choose a profile (ask the user which developer account owns this app) or create one (references/credentials-setup.md)"
else
  echo "INFO: profile=$PROFILE"
  f="$CRED_ROOT/$PROFILE/profile.env"
  if [ ! -f "$f" ]; then b "profile file $f missing"; else
    # shellcheck disable=SC1090
    source "$f"
    perms=$(stat -f %Lp "$f" 2>/dev/null); [ "${perms:-600}" = "600" ] || warn "$f is mode $perms — chmod 600"
    if [ "$PLATFORM" != "ios" ]; then
      [ -n "${PLAY_JSON_KEY:-}" ] && [ -f "$PLAY_JSON_KEY" ] && ok "Play service-account JSON present" || b "PLAY_JSON_KEY not set or file missing"
    fi
    if [ "$PLATFORM" != "android" ]; then
      [ -n "${ASC_KEY_ID:-}" ] && ok "ASC_KEY_ID set" || b "ASC_KEY_ID not set"
      [ -n "${ASC_ISSUER_ID:-}" ] && ok "ASC_ISSUER_ID set" || b "ASC_ISSUER_ID not set"
      [ -n "${ASC_KEY_PATH:-}" ] && [ -f "$ASC_KEY_PATH" ] && ok "ASC .p8 present" || b "ASC_KEY_PATH not set or file missing"
      case "$(basename "${ASC_KEY_PATH:-x}")" in "AuthKey_${ASC_KEY_ID:-}.p8") ;; *) warn "rename the .p8 to AuthKey_${ASC_KEY_ID:-<id>}.p8 — altool finds it by that name";; esac
      [ -n "${APPLE_TEAM_ID:-}" ] && ok "APPLE_TEAM_ID=$APPLE_TEAM_ID" || warn "APPLE_TEAM_ID not set (needed when the Xcode project has no team)"
    fi
  fi
fi

if [ "$PLATFORM" != "ios" ]; then
  echo "== Android signing"
  kp="$REPO/android/key.properties"
  if [ -f "$kp" ]; then
    ok "android/key.properties exists"
    sf=$(sed -n 's/^storeFile=//p' "$kp" | tr -d '\r')
    if [ -n "$sf" ]; then
      case "$sf" in /*) abs="$sf";; *) abs="$REPO/android/app/$sf";; esac
      [ -f "$abs" ] && ok "keystore found ($sf)" || b "keystore '$sf' (from key.properties, resolved against android/app/) not found"
    else b "key.properties has no storeFile"; fi
  else
    b "no android/key.properties — release would be signed with the DEBUG key; set up the upload keystore (references/credentials-setup.md §Android keystore)"
  fi
  if grep -nE 'release' -A6 "$g" 2>/dev/null | grep -qE 'signingConfigs\.(getByName\("debug"\)|debug)'; then
    warn "build.gradle can fall back to signingConfigs.debug for release — build_android.sh checks the AAB signer and blocks a debug-signed bundle"
  fi
fi

if [ "$PLATFORM" != "android" ]; then
  echo "== iOS project"
  [ -d "$REPO/ios/Runner.xcworkspace" ] || [ -d "$REPO/ios/Runner.xcodeproj" ] || b "no ios/ project"
  grep -q 'DEVELOPMENT_TEAM' "$REPO/ios/Runner.xcodeproj/project.pbxproj" 2>/dev/null && ok "DEVELOPMENT_TEAM set in project" || warn "no DEVELOPMENT_TEAM in project — build_ios.sh passes APPLE_TEAM_ID"
  grep -q 'ITSAppUsesNonExemptEncryption' "$REPO/ios/Runner/Info.plist" 2>/dev/null || warn "Info.plist lacks ITSAppUsesNonExemptEncryption — TestFlight will hold every build on 'Missing Compliance' until answered"
fi

echo "== Secrets hygiene"
if git -C "$REPO" rev-parse >/dev/null 2>&1; then
  tracked=$(git -C "$REPO" ls-files | grep -E '(^|/)key\.properties$|\.(jks|keystore|p8|p12|mobileprovision)$|service[-_]?account.*\.json$' || true)
  [ -n "$tracked" ] && warn "signing secrets are COMMITTED to git (tell the user; do not fix silently): $(echo $tracked)"
  [ -f "$REPO/android/key.properties" ] && ! git -C "$REPO" check-ignore -q android/key.properties && warn "android/key.properties is not gitignored"
fi

echo "== Verdict"
[ $blocks -eq 0 ] && echo "READY (no blocking items)" || echo "NOT READY: $blocks blocking item(s)"
exit 0
