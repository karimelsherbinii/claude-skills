#!/usr/bin/env bash
# build_ios.sh <repo> --profile NAME --build-number N [--build-name X.Y.Z] [--flavor F] [--target lib/main_x.dart]
# Archives and exports an App Store IPA on this Mac. Signing is automatic and driven by
# the profile's App Store Connect API key (-allowProvisioningUpdates), so no Apple ID has
# to be signed into Xcode. Prints IPA=<path> on success. Uploads nothing.
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"; source "$HERE/lib.sh"
REPO="${1:-.}"; shift || true
PROFILE=""; BN=""; NAME=""; FLAVOR=""; TARGET=""
while [ $# -gt 0 ]; do case "$1" in
  --profile) PROFILE="$2"; shift 2;; --build-number) BN="$2"; shift 2;; --build-name) NAME="$2"; shift 2;;
  --flavor) FLAVOR="$2"; shift 2;; --target) TARGET="$2"; shift 2;;
  *) echo "unknown arg $1"; exit 1;; esac; done
[ -n "$BN" ] || die "--build-number is required (run next_build_number.sh)"
[[ "$BN" =~ ^[0-9]+$ ]] || die "--build-number must be a plain integer, got: $BN"
PROFILE=$(resolve_profile "$PROFILE" $(ios_ids "$REPO")); load_profile "$PROFILE"
cd "$REPO" || exit 1
[ -n "$NAME" ] || { v=$(pubspec_version .); NAME=${v%%+*}; }

# 1. Let Flutter write Generated.xcconfig (version, build number, target) and run pod install.
cfg=(build ios --release --config-only --build-number "$BN" --build-name "$NAME")
[ -n "$FLAVOR" ] && cfg+=(--flavor "$FLAVOR")
[ -n "$TARGET" ] && cfg+=(--target "$TARGET")
echo "+ flutter ${cfg[*]}"
flutter "${cfg[@]}" || die "flutter build ios --config-only failed"
if [ -f ios/Podfile ] && [ ! -d ios/Pods ]; then (cd ios && pod install) || die "pod install failed"; fi

SCHEME="${FLAVOR:-Runner}"
CONFIG="Release"; [ -n "$FLAVOR" ] && CONFIG="Release-$FLAVOR"
OUT="build/ios/store-upload"; ARCHIVE="$OUT/Runner.xcarchive"; rm -rf "$OUT"; mkdir -p "$OUT"
AUTH=(-allowProvisioningUpdates
      -authenticationKeyPath "$ASC_KEY_PATH"
      -authenticationKeyID "$ASC_KEY_ID"
      -authenticationKeyIssuerID "$ASC_ISSUER_ID")
TEAM=()
if ! grep -q 'DEVELOPMENT_TEAM' ios/Runner.xcodeproj/project.pbxproj; then
  [ -n "${APPLE_TEAM_ID:-}" ] || die "project has no DEVELOPMENT_TEAM and the profile has no APPLE_TEAM_ID"
  TEAM=(DEVELOPMENT_TEAM="$APPLE_TEAM_ID")
fi

# 2. Archive.
echo "+ xcodebuild archive scheme=$SCHEME config=$CONFIG"
xcodebuild -workspace ios/Runner.xcworkspace -scheme "$SCHEME" -configuration "$CONFIG" \
  -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" \
  "${AUTH[@]}" ${TEAM[@]+"${TEAM[@]}"} archive -quiet \
  || die "archive failed — read the first 'error:' above (references/errors.md §iOS build)"

# 3. Export for App Store Connect (export only; upload is a separate, confirmed step).
TEAM_ID=$(/usr/libexec/PlistBuddy -c 'Print :ApplicationProperties:Team' "$ARCHIVE/Info.plist" 2>/dev/null || echo "${APPLE_TEAM_ID:-}")
cat > "$OUT/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>export</string>
  <key>signingStyle</key><string>automatic</string>
  <key>teamID</key><string>${TEAM_ID}</string>
  <key>uploadSymbols</key><true/>
  <key>manageAppVersionAndBuildNumber</key><false/>
</dict></plist>
EOF
echo "+ xcodebuild -exportArchive"
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$OUT/ipa" \
  -exportOptionsPlist "$OUT/ExportOptions.plist" "${AUTH[@]}" -quiet \
  || die "export failed — signing (references/errors.md §iOS signing)"

IPA=$(ls "$OUT"/ipa/*.ipa 2>/dev/null | head -1); [ -n "$IPA" ] || die "no .ipa exported"
P="$ARCHIVE/Info.plist"
bid=$(/usr/libexec/PlistBuddy -c 'Print :ApplicationProperties:CFBundleIdentifier' "$P")
ver=$(/usr/libexec/PlistBuddy -c 'Print :ApplicationProperties:CFBundleShortVersionString' "$P")
bld=$(/usr/libexec/PlistBuddy -c 'Print :ApplicationProperties:CFBundleVersion' "$P")
[ "$bld" = "$BN" ] || die "archive build number is $bld, expected $BN — Info.plist does not use \$(FLUTTER_BUILD_NUMBER)"
echo "INFO: bundle $bid  version $ver ($bld)  team $TEAM_ID  size $(du -h "$IPA" | cut -f1)"
echo "IPA=$(pwd)/$IPA"
