#!/usr/bin/env bash
# End-to-end test of the release app in the Docker emulator (tool/emulator.sh):
# installs the APK, imports the packs through the app's folder picker, then
# plays speech into the microphone and checks the captions, the translation,
# that the translation is spoken and that the other half then listens by
# itself (hands-free turn-taking). See DEVELOP.md, "End-to-end tests".
#
#   tool/e2e/run.sh <packs-dir> [apk]
#
# With E2E_INTEGRATION=1 it then also runs integration_test/ on the emulator
# (that installs a debug build, which deletes the release app and its packs, and
# downloads the packs the test needs, so it needs internet).
#
# <packs-dir> must hold (made with tool/fetch_packs.dart plus the Catalan and
# Slovak exports): vad-silero-v5 asr-en-2 asr-es-3 asr-ca asr-sk punct-romance voice-en-3
# voice-es-3 voice-ca-3 voice-sk-2 mt-en-es-2 mt-es-en-2 mt-en-ca mt-ca-en mt-en-sk mt-sk-en.
# Screenshots and recordings go to build/e2e/.
set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd)
packs=${1:?usage: tool/e2e/run.sh <packs-dir> [apk]}
apk=${2:-$root/build/app/outputs/flutter-apk/app-x86_64-release.apk}
emu="$root/tool/emulator.sh"
speech="$root/tool/e2e/speech"
out="$root/build/e2e"
app=com.tradai.tradai
mkdir -p "$out"

for p in vad-silero-v5 asr-en-2 asr-es-3 asr-ca asr-sk punct-romance voice-en-3 voice-es-3 voice-ca-3 voice-sk-2 \
  mt-en-es-2 mt-es-en-2 mt-en-ca mt-ca-en mt-en-sk mt-sk-en; do
  [ -f "$packs/$p/.installed" ] || { echo "e2e: $packs/$p is missing" >&2; exit 1; }
done

failures=0
pass() { echo "  PASS $*"; }
fail() { echo "  FAIL $*"; failures=$((failures + 1)); }

ui() { # prints "desc|x|y" for every element with a text or label
  "$emu" shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
  "$emu" shell cat /sdcard/ui.xml | grep -oE '(text|content-desc)="[^"]+"[^>]*bounds="\[[0-9]+,[0-9]+\]\[[0-9]+,[0-9]+\]"' |
    sed -E 's/^(text|content-desc)="([^"]*)".*bounds="\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\]"/\2|\3|\4|\5|\6/' |
    awk -F'|' '{printf "%s|%d|%d\n", $1, ($2+$4)/2, ($3+$5)/2}'
}

tap() { # tap LABEL-REGEX [first|last]: taps an element whose whole label matches
  local hit
  for _ in $(seq 1 20); do
    hit=$(ui | grep -E "^($1)\|" | { [ "${2:-first}" = last ] && tail -1 || head -1; })
    if [ -n "$hit" ]; then
      "$emu" shell input tap "$(cut -d'|' -f2 <<<"$hit")" "$(cut -d'|' -f3 <<<"$hit")"
      return
    fi
    sleep 1
  done
  echo "e2e: nothing labelled \"$1\" on screen" >&2
  "$emu" screenshot "$out/missing.png"
  exit 1
}

# turns_after NUMBER: the texts of the turns on screen said after turn NUMBER, one
# "number|text" per line, oldest first. Every turn is one element with the resource
# id turn-<number> (lib/ui/conversation_view.dart) and both of its languages in the
# label; the newest is always on screen, earlier ones may have scrolled away.
turns_after() {
  "$emu" shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
  "$emu" shell cat /sdcard/ui.xml | grep -oE '<node [^>]*resource-id="turn-[0-9]+"[^>]*>' |
    sed -E 's/.* resource-id="turn-([0-9]+)".* content-desc="([^"]*)".*/\1|\2/' |
    sort -t'|' -k1,1n | awk -F'|' -v after="$1" '$1 > after' || true
}

# The names of the microphone button, which are in the language of its half:
# Spanish, English, Catalan and Slovak, the languages of this test.
mic_start="Empezar a escuchar|Start listening|Comença a escoltar|Začať počúvať"
mic_stop="Dejar de escuchar|Stop listening|Deixa d(&apos;|')escoltar|Prestať počúvať"
mic_finish="Terminar de hablar|Finish speaking|Acaba de parlar|Dokončiť hovorenie"

# listening_side: prints first (top) or last (bottom) for the side that listens
# now, or nothing. The top half is rotated, so its button is higher on screen.
listening_side() {
  local screen on off
  screen=$(ui)
  on=$(grep -E "^($mic_stop|$mic_finish)\|" <<<"$screen" | head -1 | cut -d'|' -f3)
  off=$(grep -E "^($mic_start)\|" <<<"$screen" | head -1 | cut -d'|' -f3)
  [ -n "$on" ] && [ -n "$off" ] || return 0
  if [ "$on" -lt "$off" ]; then echo first; else echo last; fi
}

wait_listening() { # wait_listening first|last SECONDS
  for _ in $(seq 1 "$2"); do
    [ "$(listening_side)" = "$1" ] && return 0
    sleep 1
  done
  return 1
}

# turn NAME first|last WAV REGEX: the speaker on the top (first) or bottom (last)
# half says WAV; the translation must match REGEX and be spoken, and then, with
# hands-free turn-taking, the other half must listen without a tap.
turn() {
  local name=$1 side=$2 wav=$3 expect=$4 before other
  echo "Turn: $name"
  [ "$side" = first ] && other=last || other=first
  before=$(turns_after -1 | tail -1 | cut -d'|' -f1)
  before=${before:--1}
  if [ "$(listening_side)" != "$side" ]; then tap "$mic_start" "$side"; fi
  wait_listening "$side" 60 || fail "the $side half does not listen"
  sleep 1
  "$emu" record 30 "$out/$name.wav" &
  local recorder=$!
  sleep 1
  "$emu" mic "$wav"
  local found=""
  for _ in $(seq 1 45); do
    found=$(turns_after "$before" | cut -d'|' -f2 | grep -iE "$expect" | head -1 || true)
    [ -n "$found" ] && break
    sleep 1
  done
  "$emu" screenshot "$out/$name.png"
  if [ -n "$found" ]; then
    pass "translation matches /$expect/: $found"
  else
    fail "no translation matching /$expect/ (screen: $out/$name.png)"
  fi
  wait "$recorder" || true
  # The emulator's speaker stream is quiet (speech around -40 dBFS) and exact
  # zeros when nothing plays, so count 100 ms windows clearly above silence.
  local voiced
  voiced=$(python3 -c "
import array, math, sys, wave
w = wave.open(sys.argv[1]); a = array.array('h', w.readframes(w.getnframes()))
windows = [a[i:i + 1600] for i in range(0, len(a) - 1599, 1600)]
print(sum(1 for x in windows if math.sqrt(sum(v * v for v in x) / 1600) > 20) / 10)" "$out/$name.wav")
  if python3 -c "import sys; sys.exit(0 if float(sys.argv[1]) >= 1.0 else 1)" "$voiced"; then
    pass "translation spoken (${voiced} s of audio)"
  else
    fail "translation not spoken (${voiced} s of audio, $out/$name.wav)"
  fi
  if wait_listening "$other" 20; then
    pass "hands-free: the $other half listens after the translation"
  else
    "$emu" screenshot "$out/$name-handover.png"
    fail "hands-free: the $other half does not listen ($out/$name-handover.png)"
  fi
}

echo "Starting the emulator"
"$emu" up
"$emu" shell pm uninstall "$app" >/dev/null 2>&1 || true
"$emu" install "$apk" >/dev/null
echo "Importing packs"
"$emu" import-packs "$packs"
"$emu" shell input keyevent KEYCODE_BACK
sleep 2

# Defaults: Spanish on top, English at the bottom.
turn en-es last "$speech/en.wav" 'estaci[oó]n'
turn es-en first "$speech/es.wav" 'station'

echo "Switching to Catalan (top) and Slovak (bottom)"
tap "$mic_stop" "$(listening_side)"
sleep 1
tap 'Español' first
tap 'Català' first
sleep 2
tap 'English' last
tap 'Slovenčina' last
sleep 2
# Catalan and Slovak go through English (pivot translation).
turn ca-sk first "$speech/ca.wav" 'stanic'
turn sk-ca last "$speech/sk.wav" "estació"

if [ "${E2E_INTEGRATION:-0}" = 1 ]; then
  echo "Integration test"
  # The release split APK has a higher version code than a debug build.
  "$emu" shell pm uninstall "$app" >/dev/null 2>&1 || true
  if "$emu" test; then pass "integration_test"; else fail "integration_test"; fi
fi

if [ "$failures" -gt 0 ]; then
  echo "e2e: $failures check(s) failed"
  exit 1
fi
echo "e2e: all checks passed"
