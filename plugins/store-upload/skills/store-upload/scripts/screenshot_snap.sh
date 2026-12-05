#!/usr/bin/env bash
# screenshot_snap.sh <repo> --platform ios|android --name 01_home [--locale ar]
#                    [--device "iPhone 17 Pro Max"] [--boot] [--clean-bar]
# Saves what is on the booted simulator / running emulator right now as
#   <repo>/store/raw/<platform>/<locale>/<device-class>/<name>.png
# Use it while the app runs (flutter run -d <device>): navigate, then snap each screen.
#   --boot       iOS: boot --device (default: the largest iPhone available) and open Simulator.
#   --clean-bar  9:41, full battery, full signal (Apple's marketing look). On by default.
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"; source "$HERE/lib.sh"
REPO="${1:-}"; shift || true
PLATFORM=""; NAME=""; LOCALE=default; DEVICE=""; BOOT=0; CLEAN=1
while [ $# -gt 0 ]; do case "$1" in
  --platform) PLATFORM="$2"; shift 2;; --name) NAME="$2"; shift 2;; --locale) LOCALE="$2"; shift 2;;
  --device) DEVICE="$2"; shift 2;; --boot) BOOT=1; shift;; --clean-bar) CLEAN=1; shift;; --no-clean-bar) CLEAN=0; shift;;
  *) echo "unknown arg $1"; exit 1;; esac; done
[ -d "$REPO" ] || die "usage: screenshot_snap.sh <repo> --platform ios|android --name NN_screen"
[[ "$NAME" =~ ^[A-Za-z0-9_-]+$ ]] || die "--name like 01_home (letters, digits, _ -)"

if [ "$PLATFORM" = ios ]; then
  sims() { xcrun simctl list devices available | sed -nE 's/^ +(.+) \(([0-9A-F-]{36})\) \((Booted|Shutdown)\).*/\2|\1|\3/p'; }
  if [ $BOOT -eq 1 ]; then
    if [ -n "$DEVICE" ]; then
      udid=$(sims | awk -F'|' -v d="$DEVICE" '$2==d || $1==d {print $1; exit}')
    else   # the biggest iPhone: its screenshots are the one size Apple requires (6.9")
      udid=$(sims | grep -i 'iphone' | grep -iE 'pro max|6\.9|plus' | tail -1 | cut -d'|' -f1)
      [ -n "$udid" ] || udid=$(sims | grep -i 'iphone' | tail -1 | cut -d'|' -f1)
    fi
    [ -n "$udid" ] || die "no matching simulator — Xcode > Settings > Components (iOS), or xcrun simctl create"
    echo "+ boot $(sims | awk -F'|' -v u="$udid" '$1==u{print $2}')"
    xcrun simctl boot "$udid" 2>/dev/null || true
    open -b com.apple.iphonesimulator 2>/dev/null || open "$(xcode-select -p)/Applications/Simulator.app" 2>/dev/null || true   # the window is optional
    xcrun simctl bootstatus "$udid" -b >/dev/null 2>&1 || true
  fi
  booted=$(sims | awk -F'|' '$3=="Booted"{print $2; exit}')
  [ -n "$booted" ] || die "no booted simulator — re-run with --boot, then flutter run -d \"<device>\""
  [ $CLEAN -eq 1 ] && xcrun simctl status_bar booted override --time "9:41" --dataNetwork wifi --wifiMode active \
      --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100 >/dev/null 2>&1
  class=$(echo "$booted" | tr ' ' '_')
  out="$REPO/store/raw/ios/$LOCALE/$class/$NAME.png"; mkdir -p "$(dirname "$out")"
  xcrun simctl io booted screenshot --type=png "$out" >/dev/null 2>&1 || die "simctl screenshot failed"
elif [ "$PLATFORM" = android ]; then
  sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
  ADB=$(command -v adb || echo "$sdk/platform-tools/adb"); [ -x "$ADB" ] || die "adb not found — run setup.sh"
  serial=$("$ADB" devices | awk 'NR>1 && $2=="device"{print $1; exit}')
  [ -n "$serial" ] || die "no running emulator/device — start one (flutter emulators --launch <id>)"
  model=$("$ADB" -s "$serial" shell getprop ro.product.model | tr -d '\r' | tr ' ' '_')
  if [ $CLEAN -eq 1 ]; then   # Android demo mode: clean status bar
    "$ADB" -s "$serial" shell settings put global sysui_demo_allowed 1 >/dev/null 2>&1
    for c in "clock -e hhmm 0941" "battery -e level 100 -e plugged false" "network -e wifi show -e level 4" "network -e mobile show -e level 4" "notifications -e visible false"; do
      "$ADB" -s "$serial" shell am broadcast -a com.android.systemui.demo -e command ${c%% *} ${c#* } >/dev/null 2>&1
    done
  fi
  out="$REPO/store/raw/android/$LOCALE/$model/$NAME.png"; mkdir -p "$(dirname "$out")"
  "$ADB" -s "$serial" exec-out screencap -p > "$out" || die "screencap failed"
else die "--platform ios or android"; fi

sz=$(python3 - "$out" <<'PY'
import struct,sys
d=open(sys.argv[1],'rb').read(24); print("%dx%d"%struct.unpack('>II',d[16:24]) if d[:4]==b'\x89PNG' else '?')
PY
)
ok "saved ${out#$REPO/}  ($sz)"
