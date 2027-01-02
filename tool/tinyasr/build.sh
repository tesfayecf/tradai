#!/usr/bin/env bash
# Builds TinyASR's library (decision 0060) from its source at a fixed commit, with a fixed Rust in .sdk/rust:
#
#   tool/tinyasr/build.sh            # Android: android/app/src/main/jniLibs/<abi>/libtinyasr.so (git-ignored)
#   tool/tinyasr/build.sh --linux    # this computer: .sdk/tinyasr/libtinyasr.so, for the model tests and benchmarks
#
# tool/setup_sdk.sh runs both. What is already built from this commit, with this script, is kept.
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
# shellcheck source=tool/env.sh
. "$root/tool/env.sh"

REPOSITORY=https://github.com/dkaraush/tinyasr.git
COMMIT=c2e03f26442ab2e4b9e14c3919a85eede2f86d84
RUST=1.101.0
RUSTUP=1.29.4
RUSTUP_SHA256=dd881cd289f588cae10e098b675fe77e2dc66cba7246a2ef2381f33a0f363c13
NDK="$ANDROID_HOME/ndk/28.2.13676358/toolchains/llvm/prebuilt/linux-x86_64/bin"
API=24 # minSdk of android/app/build.gradle.kts

work="$TRADAI_SDK/tinyasr"
export RUSTUP_HOME="$TRADAI_SDK/rust/rustup" CARGO_HOME="$TRADAI_SDK/rust/cargo"
export PATH="$CARGO_HOME/bin:$PATH"
stamp="$COMMIT $(sha256sum "$0" | cut -d' ' -f1)"

toolchain() {
  if ! rustup run "$RUST" rustc --version >/dev/null 2>&1; then
    echo "Installing Rust $RUST"
    local installer
    installer="$(mktemp -d)/rustup-init" # it looks at its own name
    curl -fsSL -o "$installer" "https://static.rust-lang.org/rustup/archive/$RUSTUP/x86_64-unknown-linux-gnu/rustup-init"
    echo "$RUSTUP_SHA256  $installer" | sha256sum -c - >/dev/null
    chmod +x "$installer"
    RUSTUP_INIT_SKIP_PATH_CHECK=yes "$installer" -y -q --no-modify-path --profile minimal --default-toolchain "$RUST" >/dev/null
    rm -r "$(dirname "$installer")"
  fi
}

# Only the source: the repository also holds more than a gigabyte of models. Git checks every file against the commit.
source_code() {
  if [ "$(git -C "$work/source" rev-parse HEAD 2>/dev/null)" != "$COMMIT" ]; then
    rm -rf "$work/source"
    git init -q "$work/source"
    git -C "$work/source" remote add origin "$REPOSITORY"
    git -C "$work/source" config remote.origin.promisor true
    git -C "$work/source" config remote.origin.partialclonefilter blob:none
    git -C "$work/source" sparse-checkout set --no-cone /src/ /include/ /Cargo.toml /LICENSE
    git -C "$work/source" fetch -q --depth 1 --filter=blob:none origin "$COMMIT"
    git -C "$work/source" checkout -q FETCH_HEAD
  fi
}

# library TARGET FOLDER FLAGS...: a shared library that exports only the C API, without symbols.
library() {
  local target="$1" folder="$2"
  shift 2
  if [ -f "$folder/libtinyasr.so" ] && [ "$(cat "$work/$target.stamp" 2>/dev/null)" = "$stamp" ]; then return; fi
  echo "Building TinyASR for $target"
  toolchain
  source_code
  rustup target add --toolchain "$RUST" "$target" 2>/dev/null
  # The paths of this computer stay out of the library.
  RUSTFLAGS="-C strip=symbols --remap-path-prefix=$TRADAI_SDK=. $*" cargo "+$RUST" rustc -q --release --lib --crate-type cdylib \
    --features c-api --target "$target" --manifest-path "$work/source/Cargo.toml" --target-dir "$work/target"
  mkdir -p "$folder"
  cp "$work/target/$target/release/libtinyasr.so" "$folder/"
  echo "$stamp" > "$work/$target.stamp"
}

if [ "${1:-}" = --linux ]; then
  library x86_64-unknown-linux-gnu "$work"
else
  libs="$root/android/app/src/main/jniLibs"
  page="-C link-arg=-Wl,-z,max-page-size=16384" # Android 15 phones may have pages of 16 KB
  library aarch64-linux-android "$libs/arm64-v8a" "-C linker=$NDK/aarch64-linux-android$API-clang" "$page"
  # TinyASR needs NEON, which the compiler of the NDK assumes on 32-bit ARM too (since r21).
  library armv7-linux-androideabi "$libs/armeabi-v7a" "-C linker=$NDK/armv7a-linux-androideabi$API-clang" "-C target-feature=+neon"
  library x86_64-linux-android "$libs/x86_64" "-C linker=$NDK/x86_64-linux-android$API-clang" "$page"
fi
