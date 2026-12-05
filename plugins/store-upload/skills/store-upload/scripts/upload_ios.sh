#!/usr/bin/env bash
# upload_ios.sh --ipa PATH --profile NAME --confirmed [--skip-validate]
# Validates, then uploads an IPA to App Store Connect (lands in TestFlight) with altool and
# the profile's API key. --confirmed means the user said yes IN CHAT to the exact summary.
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"; source "$HERE/lib.sh"
IPA=""; PROFILE=""; CONFIRMED=0; VALIDATE=1
while [ $# -gt 0 ]; do case "$1" in
  --ipa) IPA="$2"; shift 2;; --profile) PROFILE="$2"; shift 2;;
  --confirmed) CONFIRMED=1; shift;; --skip-validate) VALIDATE=0; shift;;
  *) echo "unknown arg $1"; exit 1;; esac; done
[ -f "$IPA" ] || die "--ipa file not found: $IPA"
[ $CONFIRMED -eq 1 ] || die "not confirmed — show the user the summary and get an explicit yes first"
PROFILE=$(resolve_profile "$PROFILE"); load_profile "$PROFILE"
[ "$(basename "$ASC_KEY_PATH")" = "AuthKey_${ASC_KEY_ID}.p8" ] || die "the .p8 must be named AuthKey_${ASC_KEY_ID}.p8 (altool looks it up by that name)"
export API_PRIVATE_KEYS_DIR="$(dirname "$ASC_KEY_PATH")"   # altool reads the key from here; nothing is copied

log=$(mktemp -t altool); trap 'rm -f "$log"' EXIT
run() {   # altool has exited 0 on some failures, so the log is checked too
  : > "$log"
  xcrun altool "$@" --type ios --file "$IPA" --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID" 2>&1 | tee "$log"
  local rc=${PIPESTATUS[0]}
  [ "$rc" -eq 0 ] && grep -qE '\*\*\* Error|ERROR ITMS|product-errors' "$log" && rc=1
  return "$rc"
}

hint() {
  grep -q 'No suitable application records were found' "$log" && echo "HINT: no app with this bundle id in App Store Connect — create it there first (My Apps > + New App)."
  grep -qE 'bundle version must be higher|has already been used|ITMS-4238|ITMS-90189' "$log" && echo "HINT: build number already used — next_build_number.sh, rebuild."
  grep -qE '90186|90062|Pre-Release Train' "$log" && echo "HINT: this version NAME is already approved on the App Store — ask the user for a higher one (e.g. x.y.z+1) and rebuild with --build-name."
  grep -qE '401|NOT_AUTHORIZED|Unable to authenticate' "$log" && echo "HINT: API key rejected — check ASC_KEY_ID / ASC_ISSUER_ID and that the key is not revoked."
  grep -q 'ITMS-90683' "$log" && echo "HINT: a NS*UsageDescription is missing from Info.plist (the message names it)."
  grep -q 'ITMS-90717' "$log" && echo "HINT: app icon has an alpha channel — regenerate the 1024 icon without transparency."
  return 0
}

if [ $VALIDATE -eq 1 ]; then
  echo "+ altool --validate-app"
  run --validate-app || { hint; die "validation failed — references/errors.md §App Store Connect"; }
fi
echo "+ altool --upload-app"
run --upload-app || { hint; die "upload failed — references/errors.md §App Store Connect"; }
echo "UPLOADED: $(basename "$IPA") to App Store Connect. Processing takes ~5-30 min; then it appears in TestFlight (Apple emails if processing rejects it)."
