set -eu
trap 'timeout 10 adb logcat -d > device.log || true' EXIT
adb root
timeout 20 adb wait-for-device
adb shell wm size 1080x2280
adb shell wm density 440
adb shell input keyevent 82
bash scripts/android-vpn-browser.sh
python -u scripts/android-vpn-fixture.py > fixture-candidate.log 2>&1 &
python -u scripts/android-vpn-qa.py candidate/RelayDeck-Android-x86_64.apk candidate
