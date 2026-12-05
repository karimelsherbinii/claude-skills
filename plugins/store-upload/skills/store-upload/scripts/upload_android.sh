#!/usr/bin/env bash
# upload_android.sh --aab PATH --package PKG --profile NAME --track internal|alpha|beta|production
#                   [--status draft|completed] --confirmed
# upload_android.sh --promote-from internal --version-code N --package PKG --profile NAME
#                   --track production [--rollout 0.2] --confirmed
# Uploads an AAB to Google Play with fastlane supply, or (second form) moves a release that
# is already on one track to another without uploading anything. Store text, screenshots and
# changelogs are never touched. --confirmed means the user said yes IN CHAT to the
# exact app / version / track summary; without it nothing is sent.
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"; source "$HERE/lib.sh"
AAB=""; PKG=""; PROFILE=""; TRACK="internal"; STATUS="completed"; CONFIRMED=0
FROM=""; VCODE=""; ROLLOUT=""
while [ $# -gt 0 ]; do case "$1" in
  --aab) AAB="$2"; shift 2;; --package) PKG="$2"; shift 2;; --profile) PROFILE="$2"; shift 2;;
  --track) TRACK="$2"; shift 2;; --status) STATUS="$2"; shift 2;; --confirmed) CONFIRMED=1; shift;;
  --promote-from) FROM="$2"; shift 2;; --version-code) VCODE="$2"; shift 2;; --rollout) ROLLOUT="$2"; shift 2;;
  *) echo "unknown arg $1"; exit 1;; esac; done
if [ -n "$FROM" ]; then
  [ -z "$AAB" ] || die "--promote-from moves an existing release — do not pass --aab"
  case "$FROM" in internal|alpha|beta) ;; *) die "--promote-from must be internal, alpha or beta";; esac
  [ "$FROM" != "$TRACK" ] || die "--promote-from and --track are the same track"
  [[ "$VCODE" =~ ^[0-9]+$ ]] || die "--version-code N is required with --promote-from (the release to move)"
  [ -z "$ROLLOUT" ] || [[ "$ROLLOUT" =~ ^0?\.[0-9]+$ ]] || die "--rollout is a fraction between 0 and 1, e.g. 0.2"
else
  [ -f "$AAB" ] || die "--aab file not found: $AAB"
  [ -z "$VCODE$ROLLOUT" ] || die "--version-code / --rollout only go with --promote-from"
fi
[ -n "$PKG" ] || die "--package is required"
case "$TRACK" in internal|alpha|beta|production) ;; *) die "unknown track $TRACK";; esac
case "$STATUS" in draft|completed) ;; *) die "--status must be draft or completed";; esac
[ $CONFIRMED -eq 1 ] || die "not confirmed — show the user the summary and get an explicit yes first"
PROFILE=$(resolve_profile "$PROFILE" "$PKG"); load_profile "$PROFILE"
command -v fastlane >/dev/null || die "fastlane missing — brew install fastlane"
export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8 FASTLANE_DISABLE_COLORS=1 FASTLANE_SKIP_UPDATE_CHECK=1 CI=1

log=$(mktemp -t supply); trap 'rm -f "$log"' EXIT
if [ -n "$FROM" ]; then
  echo "+ fastlane supply PROMOTE  package=$PKG  $FROM → $TRACK  version_code=$VCODE  rollout=${ROLLOUT:-full}"
  mode=(--track "$FROM" --track_promote_to "$TRACK" --version_code "$VCODE"
        --track_promote_release_status completed --skip_upload_aab true --skip_upload_apk true)
  [ -n "$ROLLOUT" ] && mode+=(--rollout "$ROLLOUT")
else
  echo "+ fastlane supply  package=$PKG  track=$TRACK  status=$STATUS  aab=$(basename "$AAB")"
  mode=(--aab "$AAB" --track "$TRACK" --release_status "$STATUS")
fi
fastlane supply \
  "${mode[@]}" \
  --package_name "$PKG" \
  --json_key "$PLAY_JSON_KEY" \
  --skip_upload_metadata true \
  --skip_upload_changelogs true \
  --skip_upload_images true \
  --skip_upload_screenshots true 2>&1 | tee "$log"
rc=${PIPESTATUS[0]}

if [ "$rc" -ne 0 ]; then
  grep -q 'Only releases with status draft may be created on draft app' "$log" \
    && echo "HINT: the app was never published — re-run with --status draft, then roll the release out from Play Console once."
  grep -qiE 'version code [0-9]+ has already been used' "$log" \
    && echo "HINT: build number already used — run next_build_number.sh, rebuild with the new number."
  grep -qiE 'APK signed with a different|wrong key|signed with the wrong' "$log" \
    && echo "HINT: upload key mismatch — compare the signer SHA1 from build_android.sh with Play Console > App signing > Upload key."
  grep -qiE 'caller does not have permission|403' "$log" \
    && echo "HINT: service account lacks access — Play Console > Users and permissions: invite its email with release permissions for this app."
  grep -qiE "doesn't have any releases|Cannot promote from track" "$log" \
    && echo "HINT: no release with that version code on --promote-from — check the track with next_build_number.sh."
  grep -qiE 'Package not found' "$log" \
    && echo "HINT: no app with this package in the Play account — create the app in Play Console first (references/errors.md)."
  die "Play upload failed (exit $rc) — references/errors.md §Google Play"
fi
if [ -n "$FROM" ]; then
  echo "PROMOTED: $PKG version code $VCODE from $FROM to $TRACK (rollout ${ROLLOUT:-100%}) — Play still reviews production releases before users see them."
else
  echo "UPLOADED: $PKG to $TRACK ($STATUS) — https://play.google.com/console"
fi
