#!/usr/bin/env bash
# Installs the test APK on an emulator, starts it and checks it runs without script errors.
set -euo pipefail
APP=com.adashwanideveloper.lastbushome
mkdir -p emulator

adb install -r build/emulator.apk
adb shell 'toybox nc -w 10 api.github.com 443 </dev/null && echo "NETWORK: GitHub reachable" || echo "NETWORK: GitHub not reachable"'
adb shell appops set "$APP" REQUEST_INSTALL_PACKAGES allow
adb shell settings put secure immersive_mode_confirmations confirmed
# The emulator's own "not responding" popups would steal the test's button presses.
adb shell settings put global hide_error_dialogs 1
adb logcat -c
adb shell monkey -p "$APP" -c android.intent.category.LAUNCHER 1 >/dev/null
# Software rendering makes the first start slow; the update check runs once the title is up.
# Wait for the answer, not just for the question.
wait_for_answer() {
  for _ in $(seq 1 60); do
    sleep 3
    adb logcat -d | grep -qE 'updater: (available|no newer|check failed)' && return
  done
}
wait_for_answer
sleep 5
adb exec-out screencap -p > emulator/1-title.png

check() {
  adb logcat -d > emulator/logcat.txt
  if grep -E 'FATAL EXCEPTION|SCRIPT ERROR|Fatal signal|Program linking failed|shader failed to compile|ANR in com\.adashwani' emulator/logcat.txt; then
    echo "The game logged an error"
    exit 1
  fi
}

check
if ! adb shell pidof "$APP" >/dev/null; then
  echo "The game is not running"
  grep -E -A 20 'godot' emulator/logcat.txt | tail -60
  exit 1
fi
echo "The game started and kept running"

# The in-game update, end to end. This APK reports 1.0.0, so any release is newer.
answer() { adb logcat -d | grep -oE 'updater: (available|no newer|check failed).*' | tail -1; }
for _ in 1 2; do
  case "$(answer)" in *available*) break ;; esac
  echo "Update check said: '$(answer)'. Starting the game again."
  adb shell am force-stop "$APP"
  adb logcat -c
  sleep 20
  adb shell monkey -p "$APP" -c android.intent.category.LAUNCHER 1 >/dev/null
  wait_for_answer
  sleep 5
done
check
case "$(answer)" in
  *available*) echo "Update check said: '$(answer)'" ;;
  *"HTTP 404"*) echo "UPDATE TEST: skipped, there is no release yet"; exit 0 ;;
  *"HTTP 403"*|*"HTTP 429"*) echo "UPDATE TEST: skipped, GitHub limits how often this machine may ask"; exit 0 ;;
  *) echo "UPDATE TEST: failed, the answer was '$(answer)'"; adb logcat -d | grep 'updater: ' || true; exit 1 ;;
esac
# "Update now" has focus. As a player would, press again if nothing started or the download failed.
for _ in $(seq 1 100); do
  last=$(adb logcat -d | grep -o 'updater: .*' | tail -1)
  case "$last" in
    *downloaded*) break ;;
    *"updater: downloading"*) ;;
    *) adb shell input keyevent KEYCODE_ENTER; sleep 6 ;;
  esac
  sleep 3
done
sleep 8
adb exec-out screencap -p > emulator/2-installer.png
adb logcat -d > emulator/logcat.txt
grep -q 'updater: downloaded' emulator/logcat.txt || {
  echo "UPDATE TEST: the download did not finish"
  grep 'updater: ' emulator/logcat.txt || true
  exit 1
}

# Press the installer's own confirm button, as a player would. Android first copies
# the file ("Staging app"), and the screen cannot be read until that settles. The first time,
# it wants the player to allow installs from this game: Settings, the switch, and back.
find_button() {
  python3 - <<'PY'
import re, xml.etree.ElementTree as ET
found = {}
for node in ET.parse('emulator/installer.xml').iter('node'):
    text = node.get('text', '').lower()
    if text in ('update', 'install', 'settings', 'allow from this source'):
        x1, y1, x2, y2 = map(int, re.findall(r'\d+', node.get('bounds')))
        found.setdefault(text, ((x1 + x2) // 2, (y1 + y2) // 2))
for text, kind in (('update', 'confirm'), ('install', 'confirm'), ('allow from this source', 'allow'), ('settings', 'settings')):
    if text in found:
        print(kind, *found[text])
        break
PY
}
tap=""
allowed=""
for _ in $(seq 1 30); do
  sleep 5
  adb shell rm -f /sdcard/ui.xml
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
  adb pull /sdcard/ui.xml emulator/installer.xml >/dev/null 2>&1 || continue
  button=$(find_button || true)
  case "$button" in
    confirm*) tap=${button#* }; break ;;
    settings*) echo "Android asks whether this game may install updates"; adb shell input tap ${button#* } ;;
    # Android returns to the installer by itself; go back by hand only if it stays on the switch.
    allow*)
      if [ -z "$allowed" ]; then allowed=yes; adb shell input tap ${button#* }
      else adb shell input keyevent KEYCODE_BACK; fi ;;
  esac
done
adb exec-out screencap -p > emulator/3-confirm.png
[ -n "$tap" ] || {
  echo "UPDATE TEST: Android's installer did not appear"
  # Say what is there instead.
  adb shell dumpsys window | grep -E 'mCurrentFocus|mFocusedApp' || true
  adb shell dumpsys activity activities | grep -E 'ResumedActivity|Hist ' | head -8 || true
  grep -oE 'text="[^"]+"' emulator/installer.xml | sort -u | head -20 || true
  adb logcat -d | grep -iE 'updater: |PackageInstaller|InstallStaging|PackageManager.*(Hunted|Dead Hour|update.apk|lastbushome)|FileUriExposed|ActivityNotFound|START u0|shell_open|godot.*(error|exception)' | tail -40 || true
  exit 1
}
adb shell input tap $tap
for _ in $(seq 1 20); do
  sleep 3
  version=$(adb shell dumpsys package "$APP" | grep -m1 -oE 'versionCode=[0-9]+' | cut -d= -f2)
  [ "$version" -gt 1 ] && break
done
[ "$version" -gt 1 ] || { echo "UPDATE TEST: the new version was not installed"; exit 1; }
echo "UPDATE TEST: passed, the game updated itself to build $version"
