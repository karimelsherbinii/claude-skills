#!/usr/bin/env bash
# setup.sh [--install] [--platform android|ios|both]
# First run on a machine: checks every tool the skill needs and the credentials folder,
# prints OK / WARN / BLOCK / FIX lines. With --install it installs the missing Homebrew
# packages (fastlane, cocoapods, jq) — only after the user said yes in chat.
# Never installs Homebrew, Xcode, Flutter or Android Studio itself (they need the user).
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"; source "$HERE/lib.sh"
INSTALL=0; PLATFORM=both
while [ $# -gt 0 ]; do case "$1" in
  --install) INSTALL=1; shift;; --platform) PLATFORM="$2"; shift 2;;
  *) echo "unknown arg $1"; exit 1;; esac; done
blocks=0; missing_brew=()
fix() { echo "FIX: $*"; }
need_ios() { [ "$PLATFORM" != android ]; }
need_android() { [ "$PLATFORM" != ios ]; }

echo "== Machine"
os=$(uname -s); echo "INFO: $os $(uname -m)"
if [ "$os" != Darwin ] && need_ios; then
  warn "iOS builds need a Mac — this machine can do Android only"; PLATFORM=android
fi

echo "== Package manager"
if command -v brew >/dev/null; then ok "Homebrew $(brew --version | head -1 | awk '{print $2}')"
else
  [ "$os" = Darwin ] && { echo "BLOCK: Homebrew missing"; fix 'the user runs: /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"'; blocks=$((blocks+1)); }
fi

echo "== Tools"
if command -v flutter >/dev/null; then ok "flutter $(flutter --version 2>/dev/null | head -1 | awk '{print $2}')"
else echo "BLOCK: flutter missing"; fix "install Flutter: https://docs.flutter.dev/get-started/install (or: brew install --cask flutter)"; blocks=$((blocks+1)); fi
for t in fastlane jq; do
  if command -v "$t" >/dev/null; then ok "$t"; else echo "MISSING: $t"; missing_brew+=("$t"); fi
done
command -v python3 >/dev/null && ok "python3" || { echo "MISSING: python3"; missing_brew+=(python); }
if command -v node >/dev/null && [ "$(node -p 'process.versions.node.split(".")[0]')" -ge 22 ]; then ok "Node $(node -v) (Screenshot Studio MCP)"
else warn "Node 22+ missing — the Screenshot Studio MCP needs it"; missing_brew+=(node); fi
chrome="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
if [ -x "$chrome" ] || command -v chromium >/dev/null || command -v google-chrome >/dev/null; then ok "Chrome (framed screenshots)"
else warn "no Chrome/Chromium — framed screenshots need it (brew install --cask google-chrome); raw screenshots still work"; fi

if need_android; then
  echo "== Android"
  if command -v keytool >/dev/null && keytool -help >/dev/null 2>&1; then ok "JDK (keytool)"
  else echo "BLOCK: no JDK/keytool"; fix "install Android Studio (bundles a JDK) or: brew install --cask temurin"; blocks=$((blocks+1)); fi
  sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
  if [ -d "$sdk/platform-tools" ]; then ok "Android SDK ($sdk)"
  else echo "BLOCK: Android SDK not found"; fix "install Android Studio, open it once (SDK Manager), then: flutter doctor --android-licenses"; blocks=$((blocks+1)); fi
  command -v adb >/dev/null || [ -x "$sdk/platform-tools/adb" ] && ok "adb" || warn "adb not on PATH (needed for Android screenshots): export PATH=\"$sdk/platform-tools:\$PATH\""
fi

if need_ios; then
  echo "== iOS"
  if xcodebuild -version >/dev/null 2>&1; then
    ok "$(xcodebuild -version | head -1)"
    if xcodebuild -license check >/dev/null 2>&1; then ok "Xcode license accepted"
    else echo "BLOCK: Xcode license not accepted"; fix "the user runs (needs their password): sudo xcodebuild -license accept"; blocks=$((blocks+1)); fi
    if xcodebuild -checkFirstLaunchStatus >/dev/null 2>&1; then ok "Xcode first-launch done"
    else echo "BLOCK: Xcode first-launch setup pending"; fix "xcodebuild -runFirstLaunch (the skill may run it)"; blocks=$((blocks+1)); fi
    xcrun simctl list devices available 2>/dev/null | grep -q 'iPhone' && ok "iOS simulators available" || warn "no iPhone simulator — Xcode > Settings > Components > iOS platform"
  else echo "BLOCK: Xcode not installed or not selected"; fix "install Xcode from the App Store, then: sudo xcode-select -s /Applications/Xcode.app"; blocks=$((blocks+1)); fi
  command -v pod >/dev/null && ok "cocoapods" || { echo "MISSING: cocoapods"; missing_brew+=(cocoapods); }
fi

echo "== Credentials ($CRED_ROOT)"
if [ -d "$CRED_ROOT" ]; then
  perm=$(stat -f %Lp "$CRED_ROOT" 2>/dev/null || stat -c %a "$CRED_ROOT")
  [ "$perm" = 700 ] && ok "folder is private (700)" || { warn "folder is $perm — fixing to 700"; chmod 700 "$CRED_ROOT"; }
  n=0
  for d in "$CRED_ROOT"/*/; do
    [ -f "$d/profile.env" ] || continue; n=$((n+1)); p=$(basename "$d")
    ( set +u; source "$d/profile.env"
      has_play=no; has_asc=no
      [ -n "${PLAY_JSON_KEY:-}" ] && [ -f "$PLAY_JSON_KEY" ] && has_play=yes
      [ -n "${ASC_KEY_ID:-}" ] && [ -n "${ASC_ISSUER_ID:-}" ] && [ -f "${ASC_KEY_PATH:-/nonexistent}" ] && has_asc=yes
      echo "PROFILE: $p  play=$has_play  apple=$has_asc" )
  done
  [ $n -gt 0 ] || warn "no profiles yet — references/credentials-setup.md (or an org pack) creates one"
  [ -f "$APPS_CONF" ] && echo "INFO: apps.conf maps $(grep -c '^[^#].*=' "$APPS_CONF") app ids" || warn "no apps.conf yet"
else
  warn "no credentials folder — creating it (700)"; mkdir -p "$CRED_ROOT"; chmod 700 "$CRED_ROOT"
  echo "INFO: next: create a profile — references/credentials-setup.md"
fi

if [ ${#missing_brew[@]} -gt 0 ]; then
  echo "== Missing Homebrew packages: ${missing_brew[*]}"
  if [ $INSTALL -eq 1 ]; then
    command -v brew >/dev/null || die "Homebrew is required to install them"
    brew install "${missing_brew[@]}" || die "brew install failed"
    ok "installed: ${missing_brew[*]}"
  else
    echo "ASK: install them with: setup.sh --install   (runs: brew install ${missing_brew[*]})"
    blocks=$((blocks+1))
  fi
fi

echo "== Verdict"
if [ $blocks -eq 0 ]; then echo "READY"; else echo "NOT READY ($blocks item(s) above)"; exit 2; fi
