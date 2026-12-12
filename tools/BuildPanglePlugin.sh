#!/usr/bin/env bash
# Builds the Pangle Godot plugin AAR and stages it where the export plugin
# expects it. Requires JDK 17 and an Android SDK with build-tools 35.0.1.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$HERE/addons/pangle_android/plugin-src"
OUT="$HERE/addons/pangle_android/PanglePlugin.aar"

: "${JAVA_HOME:=C:/Program Files/Eclipse Adoptium/jdk-17.0.21.10002-hotspot}"
: "${ANDROID_HOME:=C:/Users/$USER/AppData/Local/Android/Sdk}"
: "${GRADLE:=gradle}"
export JAVA_HOME ANDROID_HOME
export PATH="$JAVA_HOME/bin:$PATH"

cd "$SRC"
"$GRADLE" assembleRelease --no-daemon

cp "$SRC/build/outputs/aar/pangle-godot-plugin-release.aar" "$OUT"
echo "Staged plugin AAR -> $OUT"
