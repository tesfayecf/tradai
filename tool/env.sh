# Source this file from the project folder before any command: . tool/env.sh
# Points Flutter, Dart, the Android SDK, Java, Gradle, the pub cache and the Python
# export environment at the project's own .sdk/ folder (made by tool/setup_sdk.sh),
# so nothing outside the project is used. See DEVELOP.md, "Toolchain".

_tradai_root="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)"
export TRADAI_SDK="$_tradai_root/.sdk"
export FLUTTER_ROOT="$TRADAI_SDK/flutter"
export ANDROID_HOME="$TRADAI_SDK/android"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export ANDROID_USER_HOME="$TRADAI_SDK/android-user"
export JAVA_HOME="$TRADAI_SDK/jdk"
export PUB_CACHE="$TRADAI_SDK/pub-cache"
export GRADLE_USER_HOME="$TRADAI_SDK/gradle"
export TRADAI_VENV="$TRADAI_SDK/venv"
case ":$PATH:" in
  *":$FLUTTER_ROOT/bin:"*) ;;
  *) export PATH="$FLUTTER_ROOT/bin:$JAVA_HOME/bin:$ANDROID_HOME/platform-tools:$PATH" ;;
esac
unset _tradai_root
