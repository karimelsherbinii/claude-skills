#!/usr/bin/env bash
# next_build_number.sh <repo> --profile NAME [--android PKG] [--ios BUNDLE_ID]
# Read-only. Asks the stores for the highest build number already used and prints
#   NEXT=<max(pubspec, every Play track, latest TestFlight) + 1>
# One shared number for both platforms keeps the two stores in step.
# A store that cannot be queried is reported as UNKNOWN, never as 0.
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"; source "$HERE/lib.sh"
REPO="${1:-.}"; shift || true
PROFILE=""; PKG=""; BID=""
while [ $# -gt 0 ]; do case "$1" in
  --profile) PROFILE="$2"; shift 2;; --android) PKG="$2"; shift 2;; --ios) BID="$2"; shift 2;;
  *) echo "unknown arg $1"; exit 1;; esac; done
PROFILE=$(resolve_profile "$PROFILE" "$PKG" "$BID"); load_profile "$PROFILE"
export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8 FASTLANE_DISABLE_COLORS=1 FASTLANE_SKIP_UPDATE_CHECK=1 FASTLANE_HIDE_TIMESTAMP=1 CI=1

v=$(pubspec_version "$REPO"); PUB=${v##*+}; [ "$PUB" = "$v" ] && PUB=0
[[ "$PUB" =~ ^[0-9]+$ ]] || { echo "WARN: pubspec build '$PUB' is not an integer — treated as 0"; PUB=0; }
echo "pubspec build=$PUB"
MAX=$PUB; unknown=0

if [ -n "$PKG" ]; then
  for t in internal alpha beta production; do
    out=$(fastlane run google_play_track_version_codes package_name:"$PKG" track:"$t" json_key:"$PLAY_JSON_KEY" 2>&1)
    codes=$(printf '%s\n' "$out" | sed -n 's/.*Result: \[\(.*\)\].*/\1/p' | tail -1 | tr -cs '0-9' '\n' | grep -E '^[0-9]+$')
    if printf '%s' "$out" | grep -q 'Result:'; then
      hi=$(printf '%s\n' $codes | sort -n | tail -1); echo "play $t: ${hi:-none}"
      [ -n "$hi" ] && [ "$hi" -gt "$MAX" ] && MAX=$hi
    else
      echo "play $t: UNKNOWN ($(printf '%s\n' "$out" | grep -iE 'error|forbidden|not found|permission' | head -1 | cut -c1-160))"
      unknown=1
    fi
  done
fi

if [ -n "$BID" ]; then
  # fastlane reads the key CONTENT from "key" (a path is not accepted). mktemp makes the
  # file mode 600; use its own name (no suffix) so the trap removes exactly what was created.
  tmp=$(mktemp -t asckey); trap 'rm -f "$tmp"' EXIT
  jq -n --arg id "$ASC_KEY_ID" --arg iss "$ASC_ISSUER_ID" --rawfile key "$ASC_KEY_PATH" \
    '{key_id:$id, issuer_id:$iss, key:$key, in_house:false}' > "$tmp" \
    || { echo "testflight: UNKNOWN (jq missing or key unreadable)"; unknown=1; }
  out=$(fastlane run latest_testflight_build_number app_identifier:"$BID" api_key_path:"$tmp" initial_build_number:0 2>&1)
  n=$(printf '%s\n' "$out" | sed -n 's/.*Result: \([0-9][0-9]*\).*/\1/p' | tail -1)
  if [ -n "$n" ]; then echo "testflight latest: $n"; [ "$n" -gt "$MAX" ] && MAX=$n
  else echo "testflight: UNKNOWN ($(printf '%s\n' "$out" | grep -iE 'error|could not|not found' | head -1 | cut -c1-160))"; unknown=1; fi
fi

echo "NEXT=$((MAX + 1))"
[ $unknown -eq 1 ] && echo "WARN: at least one store was not readable — NEXT may already be used; the upload error 'Version code N has already been used' / 'bundle version must be higher' is the backstop"
exit 0
