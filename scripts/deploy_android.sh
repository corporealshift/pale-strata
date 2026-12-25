#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APK_PATH="${ROOT_DIR}/build/pale-strata-debug.apk"
mkdir -p "${ROOT_DIR}/build"

echo "==> Exporting Pale Strata Android debug APK..."
godot --headless --path "${ROOT_DIR}/game" --export-debug "Android" "${APK_PATH}"

echo "==> Installing APK via adb..."
adb install -r "${APK_PATH}"

echo "==> Launching Pale Strata on device..."
adb shell monkey -p com.palestrata.game -c android.intent.category.LAUNCHER 1
echo "==> Done!"
