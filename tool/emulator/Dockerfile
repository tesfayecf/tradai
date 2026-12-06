# Headless Android emulator for testing Tradai. Built and driven by tool/emulator.sh.
# Needs KVM on the host (/dev/kvm). Audio goes through the emulator's gRPC API
# (audio.py): tests inject speech into the microphone and record the speaker.
FROM ubuntu:24.04

ARG CMDLINE_TOOLS=commandlinetools-linux-17093898_latest.zip
ARG CMDLINE_TOOLS_SHA1=004febf4fc1c08a429c3a8bb9811ce5b48c69652
ARG SYSTEM_IMAGE="system-images;android-35;google_apis;x86_64"
ARG GRPC_VERSION=1.71.0

ENV DEBIAN_FRONTEND=noninteractive \
    ANDROID_HOME=/opt/android \
    ANDROID_SDK_ROOT=/opt/android \
    ANDROID_AVD_HOME=/home/android/.android/avd \
    SYSTEM_IMAGE=${SYSTEM_IMAGE}
ENV PATH=$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH

RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl unzip openjdk-21-jre-headless socat python3 python3-venv \
      libgl1 libx11-6 libxcb1 libnss3 libxcomposite1 libxcursor1 libxdamage1 \
      libxi6 libxrandr2 libxtst6 libxkbfile1 libxkbcommon0 libdbus-1-3 libdrm2 \
      libgbm1 libasound2t64 libpulse0 libfontconfig1 libtinfo6 \
    && rm -rf /var/lib/apt/lists/*

RUN mkdir -p $ANDROID_HOME/cmdline-tools \
    && curl -fsSL -o /tmp/tools.zip https://dl.google.com/android/repository/$CMDLINE_TOOLS \
    && echo "$CMDLINE_TOOLS_SHA1  /tmp/tools.zip" | sha1sum -c - \
    && unzip -q /tmp/tools.zip -d $ANDROID_HOME/cmdline-tools \
    && mv $ANDROID_HOME/cmdline-tools/cmdline-tools $ANDROID_HOME/cmdline-tools/latest \
    && rm /tmp/tools.zip \
    && yes | sdkmanager --licenses >/dev/null \
    && sdkmanager --install platform-tools emulator "$SYSTEM_IMAGE" >/dev/null \
    && rm -rf /root/.android/cache \
    && chmod -R a+rX $ANDROID_HOME

# gRPC client for the emulator's audio API, generated from the emulator's own proto.
RUN python3 -m venv /opt/grpc \
    && /opt/grpc/bin/pip install --no-cache-dir grpcio==$GRPC_VERSION grpcio-tools==$GRPC_VERSION \
    && mkdir /opt/grpc/stubs \
    && /opt/grpc/bin/python -m grpc_tools.protoc -I$ANDROID_HOME/emulator/lib \
         --python_out=/opt/grpc/stubs --grpc_python_out=/opt/grpc/stubs \
         $ANDROID_HOME/emulator/lib/emulator_controller.proto

RUN useradd -m -u 1000 -s /bin/bash android 2>/dev/null || (userdel -r ubuntu && useradd -m -u 1000 -s /bin/bash android) \
    && mkdir -p /home/android/.android/avd \
    && chown -R android:android /home/android

COPY --chmod=755 entrypoint.sh /usr/local/bin/entrypoint.sh
COPY --chmod=755 audio.py /usr/local/bin/emulator-audio
USER android
WORKDIR /home/android
# The emulator's adb port is reachable from outside the container on this port.
EXPOSE 15555
VOLUME /home/android/.android/avd
HEALTHCHECK --interval=10s --timeout=5s --start-period=30s --retries=60 \
  CMD [ "$(adb -s emulator-5554 shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ]
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
