set -eu
trap 'timeout 10 adb logcat -d > device.log || true' EXIT
adb root
timeout 20 adb wait-for-device
adb shell wm size 1080x2280
adb shell wm density 440
adb shell input keyevent 82
python -u scripts/android-vpn-fixture.py > fixture.log 2>&1 &
fixture_pid=$!
cp fixture.log fixture-initial.log
mv fixture.log fixture-candidate.log
python -u scripts/android-vpn-qa.py candidate/RelayDeck-Android-x86_64.apk candidate
