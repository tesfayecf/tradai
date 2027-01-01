#!/usr/bin/env bash
# Installs the whole toolchain into the project's .sdk/ folder: Flutter, a JDK, the
# Android SDK packages the build needs, TinyASR's library with the Rust that builds
# it, the Dart packages and the Python environment for tool/opus_mt. Parts already present are kept. Then: . tool/env.sh
#
#   tool/setup_sdk.sh [--with-python]
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=tool/env.sh
. "$root/tool/env.sh"
mkdir -p "$TRADAI_SDK"

FLUTTER_VERSION=3.50.2
JDK_URL=https://github.com/adoptium/temurin21-binaries/releases/download/jdk-21.0.13.1%2B2/OpenJDK21U-jdk_x64_linux_hotspot_21.0.13.1_2.tar.gz
JDK_SHA256=bb8a93f9ae6e7a693b2b721e85dbeff26ae1a77447985a8d7afcdd9c7cf6222e
CMDLINE_TOOLS=https://dl.google.com/android/repository/commandlinetools-linux-17093898_latest.zip
CMDLINE_TOOLS_SHA1=004febf4fc1c08a429c3a8bb9811ce5b48c69652
ANDROID_PACKAGES=(platform-tools "platforms;android-36" "platforms;android-35" "platforms;android-34"
  "build-tools;36.0.0" "ndk;28.2.13676358" "cmake;3.22.1")

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

if [ ! -x "$JAVA_HOME/bin/java" ]; then
  echo "Installing the JDK"
  curl -fsSL -o "$tmp/jdk.tar.gz" "$JDK_URL"
  echo "$JDK_SHA256  $tmp/jdk.tar.gz" | sha256sum -c - >/dev/null
  mkdir -p "$JAVA_HOME" && tar xzf "$tmp/jdk.tar.gz" -C "$JAVA_HOME" --strip-components=1
fi

if [ ! -x "$FLUTTER_ROOT/bin/flutter" ]; then
  echo "Installing Flutter $FLUTTER_VERSION"
  git clone --quiet --depth 1 --branch "$FLUTTER_VERSION" https://github.com/flutter/flutter.git "$FLUTTER_ROOT"
fi

if [ ! -x "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" ]; then
  echo "Installing the Android command-line tools"
  curl -fsSL -o "$tmp/tools.zip" "$CMDLINE_TOOLS"
  echo "$CMDLINE_TOOLS_SHA1  $tmp/tools.zip" | sha1sum -c - >/dev/null
  mkdir -p "$ANDROID_HOME/cmdline-tools"
  unzip -q "$tmp/tools.zip" -d "$tmp/tools"
  mv "$tmp/tools/cmdline-tools" "$ANDROID_HOME/cmdline-tools/latest"
fi
echo "Installing Android SDK packages"
yes | "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" --licenses >/dev/null || true
"$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" --install "${ANDROID_PACKAGES[@]}" >/dev/null

echo "Building TinyASR"
"$root/tool/tinyasr/build.sh"
"$root/tool/tinyasr/build.sh" --linux

echo "Fetching Dart packages"
flutter config --no-analytics >/dev/null
flutter --disable-analytics >/dev/null 2>&1 || true
(cd "$root" && flutter pub get >/dev/null)

if [ "${1:-}" = --with-python ] && [ ! -x "$TRADAI_VENV/bin/python" ]; then
  echo "Creating the Python environment for tool/opus_mt"
  if command -v uv >/dev/null; then
    uv venv --quiet --python 3.12 "$TRADAI_VENV"
    uv pip install --quiet --python "$TRADAI_VENV/bin/python" --index-strategy unsafe-best-match \
      -r "$root/tool/opus_mt/requirements.txt"
  else
    python3 -m venv "$TRADAI_VENV"
    "$TRADAI_VENV/bin/pip" install --quiet -r "$root/tool/opus_mt/requirements.txt"
  fi
fi

echo "Toolchain ready in $TRADAI_SDK; run: . tool/env.sh"
