#!/usr/bin/env bash
# Runs the test suite with the model tests enabled, on a Linux x64 computer,
# against packs installed with `dart run tool/fetch_packs.dart <packs-dir> ...`.
#
#   tool/model_tests.sh <packs-dir> [flutter test arguments]
#
# The native libraries come from the Linux variants of the plugins in the pub
# cache, at the versions locked in pubspec.lock, and TinyASR's from tool/tinyasr/build.sh.
set -euo pipefail

packs="${1:?usage: tool/model_tests.sh <packs-dir> [flutter test arguments]}"
shift
root="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=tool/env.sh
. "$root/tool/env.sh"
pub="$PUB_CACHE/hosted/pub.dev"

locked() { # prints the locked version of a package
  awk -v p="  $1:" '$0 == p {f=1} f && /version:/ {gsub(/"/, "", $2); print $2; exit}' \
    "$root/pubspec.lock"
}

sherpa="$pub/sherpa_onnx_linux-$(locked sherpa_onnx_linux)/linux/x64"
piper="$pub/piper_phonemize-$(locked piper_phonemize)"

"$root/tool/tinyasr/build.sh" --linux

export TRADAI_SHERPA_LIB="$sherpa"
export TRADAI_TINYASR_LIB="$TRADAI_SDK/tinyasr/libtinyasr.so"
export TRADAI_ORT_LIB="$sherpa/libonnxruntime.so"
export TRADAI_PHONEMIZE_LIB="$piper/linux/x64"
export TRADAI_ESPEAK_DATA="$piper/espeak-ng-data"
export TRADAI_PACKS_ROOT="$packs"

cd "$root"
exec flutter test "$@"
