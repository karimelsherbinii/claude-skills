#!/usr/bin/env bash
# build_android.sh <repo> --build-number N [--build-name X.Y.Z] [--flavor F] [--target lib/main_x.dart]
# Builds a release AAB and proves it is signed with an upload key, not the debug key.
# Prints AAB=<path> on success. Uploads nothing.
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"; source "$HERE/lib.sh"
REPO="${1:-.}"; shift || true
BN=""; NAME=""; FLAVOR=""; TARGET=""
while [ $# -gt 0 ]; do case "$1" in
  --build-number) BN="$2"; shift 2;; --build-name) NAME="$2"; shift 2;;
  --flavor) FLAVOR="$2"; shift 2;; --target) TARGET="$2"; shift 2;;
  *) echo "unknown arg $1"; exit 1;; esac; done
[ -n "$BN" ] || die "--build-number is required (run next_build_number.sh)"
[[ "$BN" =~ ^[0-9]+$ ]] || die "--build-number must be a plain integer, got: $BN"
cd "$REPO" || exit 1
[ -n "$NAME" ] || { v=$(pubspec_version .); NAME=${v%%+*}; }

args=(build appbundle --release --build-number "$BN" --build-name "$NAME")
[ -n "$FLAVOR" ] && args+=(--flavor "$FLAVOR")
[ -n "$TARGET" ] && args+=(--target "$TARGET")
echo "+ flutter ${args[*]}"
blog=$(mktemp -t aabbuild); trap 'rm -f "$blog"' EXIT
flutter "${args[@]}" 2>&1 | tee "$blog"
[ "${PIPESTATUS[0]}" -eq 0 ] || die "flutter build appbundle failed — read the gradle error above (references/errors.md §Android build)"

# Flutter names the bundle it built; Gradle may legitimately keep an unchanged file
# when the inputs are identical, so the file's age proves nothing.
AAB=$(sed -n 's/.*Built \(.*\.aab\).*/\1/p' "$blog" | tail -1)
[ -n "$AAB" ] && [ -f "$AAB" ] || die "flutter did not report a built .aab"
vc=$(sed -n 's/^flutter.versionCode=//p' android/local.properties 2>/dev/null | tr -d '\r')
[ "$vc" = "$BN" ] || die "android/local.properties has flutter.versionCode=$vc, expected $BN — the AAB may not carry this build number"

signer=$(keytool -printcert -jarfile "$AAB" 2>/dev/null)
owner=$(printf '%s\n' "$signer" | grep -m1 '^Owner:' )
sha1=$(printf '%s\n' "$signer" | grep -m1 'SHA1:' | sed 's/.*SHA1: //')
[ -n "$owner" ] || die "AAB is not signed (keytool found no certificate)"
case "$owner" in *"Android Debug"*) die "AAB is signed with the DEBUG key ($owner) — Play rejects it. Fix android/key.properties / signingConfig";; esac

echo "INFO: signer $owner"
echo "INFO: signer SHA1 $sha1 (must equal the upload key Play Console expects: Setup > App signing > Upload key certificate)"
echo "INFO: version $NAME ($BN)  size $(du -h "$AAB" | cut -f1)"
echo "AAB=$(pwd)/$AAB"
