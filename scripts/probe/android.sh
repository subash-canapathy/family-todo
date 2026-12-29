#!/usr/bin/env bash
# CI only, on a Linux runner: starts an emulator and runs android.py on it. It goes away with lib/probe.
# Usage: android.sh <API level> <app.apk>
set -euo pipefail
image="system-images;android-$1;google_apis;x86_64"
tools="$ANDROID_HOME/cmdline-tools/latest/bin"
export ANDROID_AVD_HOME="$HOME/.android/avd" # the two tools disagree about the default
mkdir -p "$ANDROID_AVD_HOME"
echo 'KERNEL=="kvm", GROUP="kvm", MODE="0666"' | sudo tee /etc/udev/rules.d/99-kvm.rules >/dev/null
sudo udevadm control --reload-rules && sudo udevadm trigger --name-match=kvm
(yes || true) | "$tools/sdkmanager" --install "$image" emulator platform-tools >/dev/null
echo no | "$tools/avdmanager" create avd --name probe --package "$image" --device pixel_5 --force >/dev/null
"$ANDROID_HOME/emulator/emulator" -avd probe -no-window -no-audio -no-boot-anim -no-snapshot -gpu swiftshader_indirect >emulator.txt 2>&1 &
export PATH="$ANDROID_HOME/platform-tools:$PATH"
timeout 300 adb wait-for-device shell 'while [ "$(getprop sys.boot_completed)" != 1 ]; do sleep 1; done' || { tail -20 emulator.txt; exit 1; }
result=0
python3 "$(dirname "$0")/android.py" "$2" || result=$?
adb emu kill || true
exit "$result"
