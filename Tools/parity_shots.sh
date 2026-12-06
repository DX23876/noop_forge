#!/usr/bin/env bash
# Side-by-side screenshots of the same page on the iOS simulator and the Android emulator.
#
# Both apps must already be installed and a simulator and an emulator must be running: this script installs,
# builds, uninstalls and resets nothing. Each page is opened from a cold start through the debug-only start
# route both apps read (iOS `--demo-tab` / `--demo-route`, Android Intent extras `demo_tab` / `demo_route`),
# photographed on each device, and the pair is written next to each other to artifacts/parity/<name>.png.
#
# Usage: Tools/parity_shots.sh [--routes "tab:today route:goals ..."] [--appearance light|dark|both]
#          [--udid UDID] [--bundle BUNDLE_ID] [--package ANDROID_APPLICATION_ID] [--activity CLASS]
#          [--wait SECONDS] [--out DIR] [--list]
#
# An item is "tab:<name>" (iOS --demo-tab) or "route:<name>" (iOS --demo-route); a bare name is a route.
# Output files are tab-<name>.png and <name>.png, with -dark appended for the dark pass.
set -euo pipefail

DEFAULT_TABS="today trends health sleep training nutrition"
DEFAULT_ROUTES="insights trends goals applehealth settings ageless forgecycle weight energy stress"

UDID="6CA5E90A-C0CC-4208-B35C-EE3FE1DE70C2"
# The iOS bundle id follows BUNDLE_ID_PREFIX (project.yml): the private prefix from the ignored
# Config/BundleIdSecrets.xcconfig when it exists, else the committed default.
PREFIX="com.noopapp"
SECRETS="$(cd "$(dirname "$0")/.." && pwd)/Config/BundleIdSecrets.xcconfig"
if [ -f "$SECRETS" ]; then
  P="$(sed -n 's/^[[:space:]]*BUNDLE_ID_PREFIX[[:space:]]*=[[:space:]]*\([^[:space:]]*\).*/\1/p' "$SECRETS" | tail -1)"
  [ -n "$P" ] && PREFIX="$P"
fi
BUNDLE="$PREFIX.noopai"
PACKAGE="io.github.dx23876.noop.debug"
ACTIVITY="com.noop.ui.MainActivity"
WAIT=6
APPEARANCE="light"
ITEMS=""
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
OUT="$ROOT/artifacts/parity"

default_items() {
  local t r out=""
  for t in $DEFAULT_TABS; do out+="tab:$t "; done
  for r in $DEFAULT_ROUTES; do out+="route:$r "; done
  echo "$out"
}

while [ $# -gt 0 ]; do
  case "$1" in
    --routes) ITEMS="$2"; shift 2 ;;
    --appearance) APPEARANCE="$2"; shift 2 ;;
    --udid) UDID="$2"; shift 2 ;;
    --bundle) BUNDLE="$2"; shift 2 ;;
    --package) PACKAGE="$2"; shift 2 ;;
    --activity) ACTIVITY="$2"; shift 2 ;;
    --wait) WAIT="$2"; shift 2 ;;
    --out) OUT="$2"; shift 2 ;;
    --list) default_items; exit 0 ;;
    -h|--help) sed -n 2,14p "$0"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done
[ -n "$ITEMS" ] || ITEMS="$(default_items)"
case "$APPEARANCE" in light|dark|both) ;; *) echo "--appearance must be light, dark or both" >&2; exit 2 ;; esac

# --- devices -----------------------------------------------------------------------------------------------
ADB="$(command -v adb || true)"
for c in "${ANDROID_HOME:-}/platform-tools/adb" "$HOME/Library/Android/sdk/platform-tools/adb"; do
  [ -n "$ADB" ] || { [ -x "$c" ] && ADB="$c"; } || true
done
if ! xcrun simctl list devices booted 2>/dev/null | grep -q "$UDID"; then
  echo "No booted iOS simulator with UDID $UDID. Boot it first (or pass --udid)." >&2; exit 1
fi
if [ -z "$ADB" ]; then echo "adb not found (set ANDROID_HOME or put adb on PATH)." >&2; exit 1; fi
if ! "$ADB" devices | awk 'NR>1 && $2=="device"{f=1} END{exit !f}'; then
  echo "No running Android emulator or device (adb devices lists none). Start one first." >&2; exit 1
fi
if ! xcrun simctl get_app_container "$UDID" "$BUNDLE" >/dev/null 2>&1; then
  echo "iOS app $BUNDLE is not installed on $UDID." >&2; exit 1
fi
if ! "$ADB" shell pm list packages "$PACKAGE" | grep -q "package:$PACKAGE\$"; then
  echo "Android app $PACKAGE is not installed on the running device (use --package)." >&2; exit 1
fi

mkdir -p "$OUT"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

shoot_pass() {
  local suffix="$1" item kind name arg ios_args android_args base
  for item in $ITEMS; do
    case "$item" in
      tab:*) kind=tab; name="${item#tab:}"; arg="--demo-tab" ; android_args=(--es demo_tab "$name"); base="tab-$name" ;;
      route:*) kind=route; name="${item#route:}"; arg="--demo-route"; android_args=(--es demo_route "$name"); base="$name" ;;
      *) kind=route; name="$item"; arg="--demo-route"; android_args=(--es demo_route "$name"); base="$name" ;;
    esac
    echo "[$kind $name$suffix]"
    xcrun simctl launch --terminate-running-process "$UDID" "$BUNDLE" --demo-seed "$arg" "$name" >/dev/null
    # -S stops the app first, so the start route is read on a cold start.
    "$ADB" shell am start -S -W -n "$PACKAGE/$ACTIVITY" "${android_args[@]}" >/dev/null
    sleep "$WAIT"
    xcrun simctl io "$UDID" screenshot "$TMP/ios.png" >/dev/null 2>&1
    "$ADB" exec-out screencap -p > "$TMP/android.png"
    python3 -I "$HERE/parity_compose.py" "$TMP/ios.png" "$TMP/android.png" "$OUT/$base$suffix.png"
  done
}

if [ "$APPEARANCE" = light ] || [ "$APPEARANCE" = both ]; then
  if [ "$APPEARANCE" = both ]; then
    xcrun simctl ui "$UDID" appearance light >/dev/null
    "$ADB" shell cmd uimode night no >/dev/null
  fi
  shoot_pass ""
fi
if [ "$APPEARANCE" = dark ] || [ "$APPEARANCE" = both ]; then
  xcrun simctl ui "$UDID" appearance dark >/dev/null
  "$ADB" shell cmd uimode night yes >/dev/null
  shoot_pass "-dark"
fi
echo "Written to $OUT"
