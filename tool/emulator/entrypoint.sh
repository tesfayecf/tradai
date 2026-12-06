#!/bin/bash
# Creates the AVD on first run, forwards the adb port and runs the emulator in the
# foreground. Audio is reached through gRPC on port 8554 inside the container.
set -euo pipefail

AVD=tradai
RAM_MB=${EMULATOR_RAM_MB:-4096}

if [ ! -f "$ANDROID_AVD_HOME/$AVD.ini" ]; then
  echo "Creating AVD $AVD (${RAM_MB} MB RAM)"
  echo no | avdmanager -s create avd -n "$AVD" -k "$SYSTEM_IMAGE" -d pixel_6 >/dev/null
  cat >>"$ANDROID_AVD_HOME/$AVD.avd/config.ini" <<CFG
hw.ramSize=$RAM_MB
disk.dataPartition.size=8G
hw.audioInput=yes
hw.audioOutput=yes
hw.keyboard=yes
CFG
fi

# Only this container uses the AVD volume, so locks left by a killed emulator are stale.
find "$ANDROID_AVD_HOME/$AVD.avd" -maxdepth 1 -name '*.lock' -exec rm -rf {} +

# The emulator listens on 127.0.0.1 only; expose its adb port to the host.
socat TCP-LISTEN:15555,fork,reuseaddr TCP:127.0.0.1:5555 &

# There is no sound server: the microphone is fed and the speaker read through
# gRPC (emulator-audio).
exec emulator -avd "$AVD" -no-window -no-boot-anim -no-snapshot -no-metrics \
  -gpu swiftshader_indirect ${EMULATOR_AUDIO_ARGS:--audio none} -grpc 8554 \
  -ports 5554,5555 -memory "$RAM_MB" ${EMULATOR_ARGS:-}
