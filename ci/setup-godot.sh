#!/usr/bin/env bash
# Installs the Godot editor (and, with "templates", the Android export templates).
set -euo pipefail
VERSION=4.8-stable
BASE="https://github.com/godotengine/godot/releases/download/$VERSION"
mkdir -p "$HOME/godot"
cd "$HOME/godot"
if [ ! -x godot ]; then
  curl -sSL -o editor.zip "$BASE/Godot_v${VERSION}_linux.x86_64.zip"
  unzip -q editor.zip
  mv "Godot_v${VERSION}_linux.x86_64" godot
  rm editor.zip
fi
if [ "${1:-}" = "templates" ] && [ ! -f templates/android_release.apk ]; then
  curl -sSL -o templates.tpz "$BASE/Godot_v${VERSION}_export_templates.tpz"
  unzip -q templates.tpz templates/android_release.apk templates/android_debug.apk templates/version.txt
  rm templates.tpz
fi
echo "$HOME/godot" >> "$GITHUB_PATH"
