#!/usr/bin/env bash
# Builds the signed release APK and the emulator test APK.
set -euo pipefail

sed -i "s|^config/version=.*|config/version=\"1.0.$BUILD_NUMBER\"|" project.godot
sed -i "0,/^version\/code=.*/s||version/code=$BUILD_NUMBER|" export_presets.cfg

templates="$HOME/.local/share/godot/export_templates/4.8.stable"
mkdir -p "$templates" "$HOME/.config/godot" build
cp "$HOME"/godot/templates/* "$templates/"

keytool -genkeypair -keystore "$HOME/debug.keystore" -alias androiddebugkey -keyalg RSA -keysize 2048 \
  -validity 100 -storepass android -keypass android -dname "CN=Android Debug" >/dev/null 2>&1
cat > "$HOME/.config/godot/editor_settings-4.8.tres" <<SETTINGS
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/java_sdk_path = "$JAVA_HOME"
export/android/android_sdk_path = "$ANDROID_HOME"
export/android/debug_keystore = "$HOME/debug.keystore"
export/android/debug_keystore_user = "androiddebugkey"
export/android/debug_keystore_pass = "android"
SETTINGS

echo "$KEYSTORE_B64" | base64 -d > "$HOME/release.keystore"
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$HOME/release.keystore"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER=holdtight   # key alias
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$KEYSTORE_PASSWORD"

godot --headless --import
godot --headless --export-release "Android" build/Hunted24.apk
# Versions installed before the redesign look for the update under this name.
cp build/Hunted24.apk build/TheLastBusHome.apk
# The test APK reports an old version, so it exercises the in-game updater.
sed -i "s|^config/version=.*|config/version=\"1.0.0\"|" project.godot
godot --headless --export-release "Emulator" build/emulator.apk
ls -la build
test -s build/Hunted24.apk
test -s build/emulator.apk
