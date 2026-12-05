#!/usr/bin/env bash
# listing_push.sh <repo> [--profile P] [--android PKG] [--ios BUNDLE] [--what text|images|all]
#                 [--app-version X.Y.Z] (--validate | --confirmed)
# Sends the listing under <repo>/store/ (made by listing_pull.sh, edited as files, plus the
# screenshots from screenshots/) to the stores. Never uploads a binary, never submits for
# review, never touches release notes of a live release.
#   --validate   local checks (text lengths, image sizes) + Play validate_only (Google checks
#                everything, saves nothing). Apple has no dry run for listings: iOS is checked
#                locally only. Needs no confirmation — nothing is published.
#   --confirmed  the user said yes IN CHAT to the summary of what changes. Publishes.
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"; source "$HERE/lib.sh"
REPO="${1:-}"; shift || true
PROFILE=""; PKG=""; BUNDLE=""; WHAT=all; VERSION=""; MODE=""
while [ $# -gt 0 ]; do case "$1" in
  --profile) PROFILE="$2"; shift 2;; --android) PKG="$2"; shift 2;; --ios) BUNDLE="$2"; shift 2;;
  --what) WHAT="$2"; shift 2;; --app-version) VERSION="$2"; shift 2;;
  --validate) MODE=validate; shift;; --confirmed) MODE=publish; shift;;
  *) echo "unknown arg $1"; exit 1;; esac; done
[ -d "$REPO/store" ] || die "no $REPO/store — run listing_pull.sh first"
[ -n "$PKG$BUNDLE" ] || die "give --android PKG and/or --ios BUNDLE"
case "$WHAT" in text|images|all) ;; *) die "--what is text, images or all";; esac
[ -n "$MODE" ] || die "pass --validate first; --confirmed only after the user said yes to the summary"
PROFILE=$(resolve_profile "$PROFILE" "$PKG" "$BUNDLE"); load_profile "$PROFILE"
command -v fastlane >/dev/null || die "fastlane missing — run setup.sh"
fastlane_env
skip_text=false; skip_img=false
[ "$WHAT" = images ] && skip_text=true
[ "$WHAT" = text ] && skip_img=true
log=$(mktemp -t listing); j=""; trap 'rm -f "$log" ${j:+"$j"}' EXIT
rc=0

lint() {   # store limits that both stores reject on
  local f max name
  while read -r f max; do
    for name in $(find "$REPO/store" -path "*$f" 2>/dev/null); do
      n=$(python3 -c 'import sys;print(len(open(sys.argv[1],encoding="utf-8").read().rstrip("\n")))' "$name")
      [ "$n" -le "$max" ] || { echo "BLOCK: ${name#$REPO/} is $n chars (max $max)"; rc=2; }
    done
  done <<'EOF'
/title.txt 30
/short_description.txt 80
/full_description.txt 4000
/name.txt 30
/subtitle.txt 30
/keywords.txt 100
/promotional_text.txt 170
/description.txt 4000
EOF
}
[ "$skip_text" = true ] || lint
if [ "$skip_img" = false ]; then
  python3 "$HERE/check_images.py" "$REPO/store" | grep -v '^OK:' || rc=2
fi
[ $rc -eq 0 ] || die "fix the items above first"

if [ -n "$PKG" ]; then
  [ -d "$REPO/store/android" ] || die "no $REPO/store/android"
  echo "+ Play listing  $PKG  what=$WHAT  mode=$MODE"
  fastlane supply --package_name "$PKG" --json_key "$PLAY_JSON_KEY" \
    --metadata_path "$REPO/store/android" \
    --skip_upload_apk true --skip_upload_aab true --skip_upload_changelogs true \
    --skip_upload_metadata $skip_text --skip_upload_images $skip_img --skip_upload_screenshots $skip_img \
    --sync_image_upload true --rescue_changes_not_sent_for_review true \
    --validate_only $( [ $MODE = validate ] && echo true || echo false ) 2>&1 | tee "$log" \
    | grep -vE '^\s*$|^\||^\+-' | tail -15
  prc=${PIPESTATUS[0]}
  # fastlane's validate never passes changesNotSentForReview, so accounts that need it always end
  # on that one error after Google checked the edit: that is a pass for validation.
  if [ $prc -ne 0 ] && [ $MODE = validate ] && grep -q 'changesNotSentForReview' "$log" \
     && [ "$(grep -c '^\[!\]' "$log")" -le 1 ]; then
    prc=0; echo "INFO: Google checked the edit; this account needs listing changes sent for review by hand after the real push."
  fi
  if [ $prc -ne 0 ]; then
    rc=1
    grep -qiE 'caller does not have permission|403' "$log" && echo "HINT: the service account needs 'Manage store presence' on this app (Play Console > Users and permissions)."
    grep -qiE 'image.*(dimension|size)|too (small|large)' "$log" && echo "HINT: a screenshot/graphic has the wrong size — references/screenshots.md §sizes."
    grep -qi 'changesNotSentForReview' "$log" && echo "HINT: this account needs changes sent for review by hand: Play Console > Publishing overview > Send changes for review."
  else
    ok "Play: $( [ $MODE = validate ] && echo 'validated, nothing saved' || echo 'listing saved')"
    [ $MODE = publish ] && grep -qi 'changesNotSentForReview\|not sent for review' "$log" && echo "INFO: saved but NOT sent for review — Play Console > Publishing overview > Send changes for review."
  fi
fi

if [ -n "$BUNDLE" ]; then
  [ -d "$REPO/store/ios/metadata" ] || [ -d "$REPO/store/ios/screenshots" ] || die "no $REPO/store/ios"
  echo "+ App Store listing  $BUNDLE  what=$WHAT  mode=$MODE"
  if [ $MODE = validate ]; then
    ok "App Store: local checks passed (Apple has no listing dry run; the real check is the --confirmed push)"
  else
  j=$(asc_json)
  extra=(); [ -n "$VERSION" ] && extra+=(--app_version "$VERSION")
  [ "$skip_img" = false ] && extra+=(--overwrite_screenshots true)
  fastlane deliver --api_key_path "$j" --app_identifier "$BUNDLE" \
    --metadata_path "$REPO/store/ios/metadata" --screenshots_path "$REPO/store/ios/screenshots" \
    --skip_binary_upload true --submit_for_review false --automatic_release false --force true \
    --skip_metadata $skip_text --skip_screenshots $skip_img \
    --run_precheck_before_submit false --precheck_include_in_app_purchases false \
    "${extra[@]}" 2>&1 | tee "$log" \
    | grep -vE '^\s*$|^\||^\+-|Writing to' | tail -15
  if [ "${PIPESTATUS[0]}" -ne 0 ] || grep -qE 'Error|\[!\]' "$log"; then
    rc=1
    grep -q 'Could not find an edit version' "$log" && echo "HINT: no version in 'Prepare for Submission' — ask the user for the next version number and re-run with --app-version X.Y.Z (creates it)."
    grep -qiE 'dimensions|Invalid screenshot|wrong size' "$log" && echo "HINT: screenshot size not accepted — references/screenshots.md §sizes."
  else ok "App Store: listing saved (not submitted for review)"; fi
  fi
fi
[ $rc -eq 0 ] || die "listing push failed — read the lines above"
