#!/usr/bin/env bash
# Shared helpers for the store-upload scripts. Sourced, never run.
# Never echoes a secret value: only paths, ids and "set"/"missing".

CRED_ROOT="${STORE_CREDENTIALS_DIR:-$HOME/.store-credentials}"
APPS_CONF="$CRED_ROOT/apps.conf"
# Optional machine/org settings (an org pack writes it): KEYSTORE_DIR, DEFAULT_PROFILE
[ -f "$CRED_ROOT/config.env" ] && source "$CRED_ROOT/config.env"
KEYSTORE_DIR="${KEYSTORE_DIR:-$CRED_ROOT/keystores}"

die()  { echo "BLOCK: $*" >&2; exit 2; }
warn() { echo "WARN: $*"; }
ok()   { echo "OK: $*"; }

# load_profile <name> — sources $CRED_ROOT/<name>/profile.env
load_profile() {
  local name="$1"
  [ -n "$name" ] || die "no --profile given (see references/credentials-setup.md)"
  local f="$CRED_ROOT/$name/profile.env"
  [ -f "$f" ] || die "profile '$name' not found at $f"
  PROFILE_DIR="$CRED_ROOT/$name"
  # shellcheck disable=SC1090
  source "$f"
}

# profile_for <id> — looks the app id up in apps.conf (id=profile)
profile_for() {
  [ -f "$APPS_CONF" ] || return 0
  awk -F= -v id="$1" '$1==id {print $2; exit}' "$APPS_CONF" | tr -d '[:space:]'
}

pubspec_version() {   # prints "1.2.3+45"
  sed -n 's/^version:[[:space:]]*//p' "$1/pubspec.yaml" | head -1 | sed 's/[[:space:]]*#.*//' | tr -d "\"' \r"
}

gradle_file() {
  ls "$1"/android/app/build.gradle.kts "$1"/android/app/build.gradle 2>/dev/null | head -1
}

android_ids() {      # every applicationId (one per flavor), unique
  local g; g=$(gradle_file "$1"); [ -n "$g" ] || return 0
  grep -E '^\s*applicationId' "$g" | sed -E 's/.*applicationId[[:space:]]*=?[[:space:]]*"([^"]+)".*/\1/' | sort -u
}

ios_ids() {          # bundle ids of the app targets (tests/extensions dropped), unique
  local p="$1/ios/Runner.xcodeproj/project.pbxproj"; [ -f "$p" ] || return 0
  grep -E 'PRODUCT_BUNDLE_IDENTIFIER = ' "$p" \
    | sed -E 's/.*= "?([^";]+)"?;.*/\1/' \
    | grep -viE 'tests?$|RunnerTests|\.(widget|extension|notification|share|intent)' | sort -u
}

# resolve_profile <given> <id...> — the given profile, else the first id found in apps.conf,
# else DEFAULT_PROFILE from config.env. Prints nothing when none applies.
resolve_profile() {
  local given="$1"; shift
  [ -n "$given" ] && { echo "$given"; return; }
  local id p; for id in "$@"; do [ -n "$id" ] || continue; p=$(profile_for "$id"); [ -n "$p" ] && { echo "$p"; return; }; done
  [ -n "${DEFAULT_PROFILE:-}" ] && echo "$DEFAULT_PROFILE"
}

# fastlane_env — quiet, UTF-8, non-interactive fastlane
fastlane_env() {
  export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8 FASTLANE_DISABLE_COLORS=1 FASTLANE_SKIP_UPDATE_CHECK=1 \
         FASTLANE_HIDE_TIMESTAMP=1 FASTLANE_HIDE_CHANGELOG=1 CI=1
}

# asc_json — writes the App Store Connect key as the JSON fastlane wants (key CONTENT, not
# path) to a private temp file and prints its path. Caller removes it (trap).
asc_json() {
  [ -f "${ASC_KEY_PATH:-}" ] || die "ASC_KEY_PATH missing in the profile"
  command -v jq >/dev/null || die "jq missing — run setup.sh"
  local t; t=$(mktemp -t asckey) || die "mktemp failed"; chmod 600 "$t"
  jq -n --arg id "$ASC_KEY_ID" --arg iss "$ASC_ISSUER_ID" --rawfile key "$ASC_KEY_PATH" \
     '{key_id:$id, issuer_id:$iss, key:$key, in_house:false}' > "$t"
  echo "$t"
}
