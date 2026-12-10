#!/usr/bin/env bash
set -euo pipefail

if ! command -v adb >/dev/null 2>&1; then
  echo "ERROR: adb not found in PATH."
  exit 1
fi

SERIAL="${1:-}"
if [ -z "$SERIAL" ]; then
  DEVICES=$(adb devices | tr -d '\r' | awk 'NR>1 && $2=="device" {print $1}')
  COUNT=$(echo "$DEVICES" | grep -c . || true)
  if [ "$COUNT" -eq 0 ]; then
    echo "ERROR: No authorized ADB device connected."
    adb devices -l
    exit 1
  elif [ "$COUNT" -gt 1 ]; then
    echo "Multiple ADB devices detected. Pass serial as first argument:"
    adb devices -l
    exit 1
  fi
  SERIAL="$DEVICES"
fi

ADB="adb -s $SERIAL"

echo "=== 1. Device Info ($SERIAL) ==="
echo "Android: $($ADB shell getprop ro.build.version.release | tr -d '\r')"
echo "Brand:   $($ADB shell getprop ro.product.brand | tr -d '\r')"
echo "Model:   $($ADB shell getprop ro.product.model | tr -d '\r')"
echo "ABI:     $($ADB shell getprop ro.product.cpu.abi | tr -d '\r')"
echo "Build:   $($ADB shell getprop ro.build.display.id | tr -d '\r')"

echo ""
echo "=== 2. Google HTTPS Connectivity ==="
if $ADB shell "command -v curl >/dev/null 2>&1"; then
  for url in https://www.google.com/generate_204 https://play.googleapis.com/generate_204; do
    code=$($ADB shell "curl -s -o /dev/null -m 8 -w '%{http_code}' '$url'" 2>/dev/null | tr -d '\r' || echo "ERR")
    echo "$code  $url"
  done
else
  echo "NO_CURL (device has no curl binary; test connectivity via Play Store or browser)"
fi

echo ""
echo "=== 3. GMS & GBox Packages ==="
DISABLED_LIST=$($ADB shell pm list packages -d 2>/dev/null | tr -d '\r' || true)
for pkg in com.google.android.gms com.google.android.gsf com.android.vending com.gbox.android; do
  path=$($ADB shell pm path "$pkg" 2>/dev/null | head -1 | tr -d '\r' || true)
  if [ -n "$path" ]; then
    disabled=$(echo "$DISABLED_LIST" | grep -qx "package:$pkg" && echo "DISABLED" || echo "ENABLED")
    loc=$(echo "$path" | grep -q "/data/app/" && echo "USER_APP(/data/app)" || echo "SYSTEM_APP")
    echo "$pkg | $disabled | $loc | $path"
  else
    echo "$pkg | NOT_INSTALLED"
  fi
done

echo ""
echo "=== 4. Recent GMS/GBox Fatal Errors or Background Interceptions ==="
$ADB logcat -d -t 500 2>/dev/null | tr -d '\r' | grep -E "INTERACT_ACROSS_USERS|Process was restricted in background|CommonInterception.*(gms|vending)|StepOSFreeze.*(gms|gbox|vending)|GmsClient.*unable to connect" | tail -10 || true
