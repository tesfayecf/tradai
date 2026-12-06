#!/usr/bin/env bash
# Android emulator in Docker for testing Tradai. See DEVELOP.md, "Emulator in Docker".
#
#   tool/emulator.sh build            build the image (once, about 4 GB)
#   tool/emulator.sh up               start the emulator and connect adb (waits for boot)
#   tool/emulator.sh install [apk]    install an APK (default: the x86_64 release build)
#   tool/emulator.sh import-packs DIR copy a packs folder and import it through the app's picker
#   tool/emulator.sh mic FILE.wav     play a 16-bit WAV into the emulator's microphone
#   tool/emulator.sh record SECONDS OUT.wav   record what the emulator plays
#   tool/emulator.sh screenshot OUT.png
#   tool/emulator.sh test             run integration_test/ against the emulator
#   tool/emulator.sh logs | shell | down | reset
#
# The AVD (including installed apps and packs) lives in a Docker volume and survives
# `down`; `reset` deletes it. Needs Docker and KVM (/dev/kvm) on the host.
set -euo pipefail

IMAGE=${TRADAI_EMULATOR_IMAGE:-tradai-emulator}
NAME=${TRADAI_EMULATOR_NAME:-tradai-emulator}
VOLUME=${NAME}-avd
PORT=${TRADAI_EMULATOR_PORT:-15555}
SERIAL=127.0.0.1:$PORT
ROOT=$(cd "$(dirname "$0")/.." && pwd)
# shellcheck source=tool/env.sh
. "$ROOT/tool/env.sh"
ADB=${ADB:-$ANDROID_HOME/platform-tools/adb}
APP=com.tradai.tradai

die() { echo "emulator.sh: $*" >&2; exit 1; }
adb_() { "$ADB" -s "$SERIAL" "$@"; }
in_container() { docker exec -i "$NAME" "$@"; }

wait_boot() {
  echo "Waiting for the emulator to boot..."
  for _ in $(seq 1 180); do
    if [ "$(docker inspect -f '{{.State.Running}}' "$NAME" 2>/dev/null)" != true ]; then
      docker logs --tail 30 "$NAME" >&2 || true
      die "the container stopped"
    fi
    if [ "$(in_container adb -s emulator-5554 shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ]; then
      "$ADB" connect "$SERIAL" >/dev/null
      adb_ wait-for-device
      adb_ shell settings put global window_animation_scale 0
      adb_ shell settings put global transition_animation_scale 0
      adb_ shell settings put global animator_duration_scale 0
      echo "Ready: adb -s $SERIAL"
      return
    fi
    sleep 2
  done
  die "boot timed out"
}

# Taps the first element whose text or accessibility label matches the extended
# regular expression $1 in full (Flutter widgets expose their labels as
# content-desc), scrolling if needed.
tap_text() {
  local bounds
  for _ in $(seq 1 15); do
    adb_ shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
    bounds=$(adb_ shell cat /sdcard/ui.xml | grep -oE "(text|content-desc)=\"($1)\"[^>]*bounds=\"[^\"]*\"" | head -1 |
      grep -o 'bounds="[^"]*"' | grep -o '[0-9]\+' | tr '\n' ' ' || true)
    if [ -n "$bounds" ]; then
      set -- $bounds
      adb_ shell input tap $(( ($1 + $3) / 2 )) $(( ($2 + $4) / 2 ))
      return
    fi
    adb_ shell input swipe 540 1800 540 900 200 >/dev/null 2>&1 || true
    sleep 1
  done
  die "no element with text \"$1\" on screen"
}

cmd=${1:-}; shift || true
case "$cmd" in
  build)
    docker build -t "$IMAGE" "$ROOT/tool/emulator"
    ;;
  up)
    [ -e /dev/kvm ] || die "/dev/kvm is missing: enable KVM on the host"
    if [ "$(docker inspect -f '{{.State.Running}}' "$NAME" 2>/dev/null)" != true ]; then
      docker rm -f "$NAME" >/dev/null 2>&1 || true
      docker run -d --name "$NAME" \
        --device /dev/kvm --group-add "$(stat -c %g /dev/kvm)" \
        -v "$VOLUME":/home/android/.android/avd \
        -p "127.0.0.1:$PORT:15555" \
        -e EMULATOR_RAM_MB="${EMULATOR_RAM_MB:-4096}" \
        "$IMAGE" >/dev/null
    fi
    wait_boot
    ;;
  install)
    apk=${1:-$ROOT/build/app/outputs/flutter-apk/app-x86_64-release.apk}
    [ -f "$apk" ] || die "$apk not found: flutter build apk --release --split-per-abi"
    adb_ install -r -g "$apk"
    ;;
  import-packs)
    dir=${1:?packs folder}
    adb_ shell rm -rf /sdcard/Download/tradai-packs
    adb_ shell mkdir -p /sdcard/Download/tradai-packs
    for pack in "$dir"/*/; do
      [ -f "$pack/.installed" ] && adb_ push "$pack" /sdcard/Download/tradai-packs/ >/dev/null
    done
    adb_ shell am force-stop "$APP"
    adb_ shell am start -n "$APP/.MainActivity" >/dev/null
    sleep 6
    tap_text 'Language packs[^"]*'
    sleep 2
    tap_text "Import from a folder"
    sleep 2
    tap_text "Download"
    sleep 2
    tap_text "tradai-packs"
    sleep 2
    tap_text "USE THIS FOLDER"
    sleep 2
    tap_text "ALLOW"
    echo "Importing..."
    for _ in $(seq 1 300); do
      adb_ shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
      if adb_ shell cat /sdcard/ui.xml | grep -qE '(text|content-desc)="(Imported [0-9]+ packs?|Import failed[^"]*)"'; then
        adb_ shell cat /sdcard/ui.xml | grep -oE '(text|content-desc)="(Imported [0-9]+ packs?|Import failed[^"]*)"'
        exit 0
      fi
      sleep 2
    done
    die "import did not finish"
    ;;
  mic)
    file=${1:?wav file}
    docker exec -i "$NAME" emulator-audio inject < "$file"
    ;;
  record)
    seconds=${1:?seconds}; out=${2:?output wav}
    docker exec "$NAME" emulator-audio record "$seconds" > "$out"
    ;;
  screenshot)
    adb_ exec-out screencap -p > "${1:?output png}"
    ;;
  test)
    cd "$ROOT" && flutter test integration_test -d "$SERIAL" "$@"
    ;;
  logs) docker logs -f "$NAME" ;;
  shell) adb_ shell "$@" ;;
  down)
    "$ADB" disconnect "$SERIAL" >/dev/null 2>&1 || true
    docker exec "$NAME" adb -s emulator-5554 emu kill >/dev/null 2>&1 || true
    docker stop -t 30 "$NAME" >/dev/null 2>&1 || true
    docker rm -f "$NAME" >/dev/null 2>&1 || true
    ;;
  reset)
    "$0" down
    docker volume rm "$VOLUME" >/dev/null 2>&1 || true
    ;;
  *) sed -n '2,16p' "$0"; exit 1 ;;
esac
