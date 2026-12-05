#!/usr/bin/env bash
# listing_pull.sh <repo> [--profile P] [--android PKG] [--ios BUNDLE] [--no-images (iOS screenshots)]
# Downloads the CURRENT store listing (text + images/screenshots) into <repo>/store/ so it can
# be edited as files and pushed back with listing_push.sh. Read-only on the stores.
#   <repo>/store/android/<locale>/{title,short_description,full_description,video}.txt + images/
#   <repo>/store/ios/metadata/<locale>/{name,subtitle,description,keywords,...}.txt
#   <repo>/store/ios/screenshots/<locale>/*.png
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"; source "$HERE/lib.sh"
REPO="${1:-}"; shift || true
PROFILE=""; PKG=""; BUNDLE=""; IMAGES=1; FORCE=0
while [ $# -gt 0 ]; do case "$1" in
  --profile) PROFILE="$2"; shift 2;; --android) PKG="$2"; shift 2;; --ios) BUNDLE="$2"; shift 2;;
  --no-images) IMAGES=0; shift;; --force) FORCE=1; shift;; *) echo "unknown arg $1"; exit 1;; esac; done
[ -d "$REPO" ] || die "usage: listing_pull.sh <repo> [--android PKG] [--ios BUNDLE]"
[ -n "$PKG$BUNDLE" ] || die "give --android PKG and/or --ios BUNDLE"
PROFILE=$(resolve_profile "$PROFILE" "$PKG" "$BUNDLE"); load_profile "$PROFILE"
command -v fastlane >/dev/null || die "fastlane missing — run setup.sh"
fastlane_env
OUT="$REPO/store"; mkdir -p "$OUT"
rc=0
quiet() { grep -vE '^\s*$|^\||^\+-|Writing to|Looking for|Summary for|^-+$' | tail -"${1:-12}"; }
# the reviewer login, phone and email come down with the iOS metadata: never commit them
[ -f "$OUT/.gitignore" ] || printf '%s\n' '# store-upload: App Review contact + demo login (secrets)' 'ios/metadata/review_information/' > "$OUT/.gitignore"
aside() {   # an earlier pull is kept, never overwritten silently
  local d="$1"; [ -e "$d" ] || return 0
  [ -z "$(ls -A "$d" 2>/dev/null)" ] && { rmdir "$d"; return 0; }
  [ $FORCE -eq 1 ] || die "$d already has a pulled listing — edit it, or re-run with --force (the old copy is kept as .bak)"
  mv "$d" "$d.bak-$(date +%Y%m%d-%H%M%S)" && warn "previous copy moved to $(basename "$d").bak-*"
}

if [ -n "$PKG" ]; then
  echo "+ Play listing  $PKG  → $OUT/android"
  aside "$OUT/android"
  ( cd "$OUT" && fastlane supply init --package_name "$PKG" --json_key "$PLAY_JSON_KEY" \
      --metadata_path "$OUT/android" 2>&1 | quiet 12 ) || rc=1
  n=$(find "$OUT/android" -name '*.txt' 2>/dev/null | wc -l | tr -d ' ')
  [ "$n" -gt 0 ] && ok "Play: $n text files, locales: $(ls "$OUT/android" | grep -v images | tr '\n' ' ')" || { warn "Play: nothing downloaded"; rc=1; }
fi

if [ -n "$BUNDLE" ]; then
  echo "+ App Store listing  $BUNDLE  → $OUT/ios"
  j=$(asc_json); trap 'rm -f "$j"' EXIT
  aside "$OUT/ios/metadata"; mkdir -p "$OUT/ios/metadata"
  ( cd "$OUT" && fastlane deliver download_metadata --api_key_path "$j" --app_identifier "$BUNDLE" \
      --metadata_path "$OUT/ios/metadata" --force true 2>&1 | quiet 6 ) || rc=1
  if [ $IMAGES -eq 1 ]; then
    aside "$OUT/ios/screenshots"; mkdir -p "$OUT/ios/screenshots"
    for live in false true; do   # no version in edit → fall back to the live one
      log=$(cd "$OUT" && fastlane deliver download_screenshots --api_key_path "$j" --app_identifier "$BUNDLE" \
        --screenshots_path "$OUT/ios/screenshots" --use_live_version $live 2>&1)
      echo "$log" | grep -q 'Could not find an edit version' || break
    done
    echo "$log" | quiet 4
    ok "App Store screenshots: $(find "$OUT/ios/screenshots" -name '*.png' -o -name '*.jpg' | wc -l | tr -d ' ') files"
  fi
  n=$(find "$OUT/ios/metadata" -name '*.txt' 2>/dev/null | wc -l | tr -d ' ')
  [ "$n" -gt 0 ] && ok "App Store: $n text files" || { warn "App Store: nothing downloaded"; rc=1; }
fi

echo "INFO: edit the files under $OUT, then listing_push.sh (validate first, then --confirmed)"
[ $rc -eq 0 ] || exit 1
