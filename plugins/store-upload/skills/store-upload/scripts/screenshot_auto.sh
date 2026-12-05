#!/usr/bin/env bash
# screenshot_auto.sh <repo> [--install] [--device "Store iPhone 6.9"|<android-serial>] [--locale ar]
# Drives the app with integration_test and saves one PNG per binding.takeScreenshot('NN_x') into
#   <repo>/store/raw/<ios|android>/<locale>/<Device_Name>/NN_x.png   (what frame_screenshots.py reads)
#   --install  copy the two templates (assets/auto-capture) into the repo if missing and add
#              integration_test to dev_dependencies. Then edit the STEPS in
#              integration_test/screenshots_test.dart before the first run.
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"; source "$HERE/lib.sh"
REPO="${1:-}"; shift || true
INSTALL=0; DEVICE=""; LOCALE=default
while [ $# -gt 0 ]; do case "$1" in
  --install) INSTALL=1; shift;; --device) DEVICE="$2"; shift 2;; --locale) LOCALE="$2"; shift 2;;
  *) echo "unknown arg $1"; exit 1;; esac; done
[ -f "$REPO/pubspec.yaml" ] || die "usage: screenshot_auto.sh <flutter-repo> [--install] [--device X] [--locale L]"
TPL="$HERE/../assets/auto-capture"
T="$REPO/integration_test/screenshots_test.dart"; DRV="$REPO/test_driver/screenshot_driver.dart"
if [ $INSTALL -eq 1 ]; then
  pkg=$(sed -nE 's/^name:[[:space:]]*([A-Za-z0-9_]+).*/\1/p' "$REPO/pubspec.yaml" | head -1)
  mkdir -p "$REPO/integration_test" "$REPO/test_driver"
  [ -f "$DRV" ] || { cp "$TPL/screenshot_driver.dart" "$DRV"; ok "added ${DRV#$REPO/}"; }
  [ -f "$T" ] || { sed "s/APP_PACKAGE/$pkg/" "$TPL/screenshots_test.dart" > "$T"; ok "added ${T#$REPO/} — edit its STEPS"; }
  grep -qE '^[[:space:]]+integration_test:' "$REPO/pubspec.yaml" || \
    ( cd "$REPO" && flutter pub add 'dev:integration_test:{"sdk":"flutter"}' >/dev/null && ok "integration_test added to dev_dependencies" )
  exit 0
fi
[ -f "$T" ] && [ -f "$DRV" ] || die "no templates in the repo — run with --install first"
grep -q 'APP_PACKAGE' "$T" && die "${T#$REPO/} still imports APP_PACKAGE — set the app's package name"

devs=$(cd "$REPO" && flutter devices --machine 2>/dev/null)
pick=$(python3 - "$DEVICE" <<PY
import json,sys
want=sys.argv[1].lower(); ds=json.loads('''$devs''' or '[]')
ds=[d for d in ds if d.get("targetPlatform","").startswith(("ios","android"))]
m=[d for d in ds if want and (want==d["id"].lower() or want==d["name"].lower())] or ([] if want else ds)
print(f'{m[0]["id"]}|{m[0]["name"]}|{"ios" if m[0]["targetPlatform"].startswith("ios") else "android"}' if m else "")
PY
)
[ -n "$pick" ] || die "no running ${DEVICE:-iOS simulator / Android emulator} — boot one (screenshot_snap.sh --boot) and retry"
id=${pick%%|*}; rest=${pick#*|}; name=${rest%|*}; plat=${rest##*|}
out="$REPO/store/raw/$plat/$LOCALE/$(echo "$name" | tr ' ' '_')"; mkdir -p "$out"
if [ "$plat" = ios ]; then   # clean status bar, like screenshot_snap.sh
  xcrun simctl status_bar "$id" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100 >/dev/null 2>&1
fi
[ "$plat" = ios ] && for b in $(ios_ids "$REPO"); do xcrun simctl privacy "$id" grant all "$b" >/dev/null 2>&1; done
echo "+ flutter drive on $name ($plat) → ${out#$REPO/}  (if the app asks for a permission, tap Allow on the device)"
log="$REPO/store/raw/.last_drive.log"; mark=$(mktemp -t shotmark); trap 'rm -f "$mark"' EXIT
( cd "$REPO" && SHOTS_DIR="$out" flutter drive --driver=test_driver/screenshot_driver.dart \
    --target=integration_test/screenshots_test.dart -d "$id" --dart-define=SHOT_LOCALE="$LOCALE" ) >"$log" 2>&1
rc=$?
n=$(find "$out" -name '*.png' -newer "$mark" | wc -l | tr -d ' ')
if [ $rc -ne 0 ] || [ "$n" -eq 0 ]; then
  # the Flutter exception block says which step broke; the build errors say why it did not start
  awk '/EXCEPTION CAUGHT/{on=1} on{print; if (++k>30) exit}' "$log"
  grep -E '^Error|error:|Could not build' "$log" | head -8
  grep -q 'never called runApp' "$log" && echo "HINT: main() waits on something a test cannot answer — usually a permission dialog (notifications, tracking, location) before runApp. Tap Allow once in the Simulator/emulator window during a run (the choice is kept for later runs), or move the request after runApp. iOS: xcrun simctl privacy <device> grant all <bundle> covers photos/location/contacts, not notifications."
  die "flutter drive failed (rc=$rc, $n shots) — full log: ${log#$REPO/}"
fi
ls -1 "$out"/*.png | sed "s#$REPO/#OK: #"
ok "$n screenshots — next: frame_screenshots.py $REPO"
