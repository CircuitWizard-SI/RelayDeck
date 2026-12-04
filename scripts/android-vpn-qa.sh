set -eu
trap 'timeout 10 adb logcat -d > device.log || true' EXIT
adb root
timeout 20 adb wait-for-device
adb shell wm size 1080x2280
adb shell wm density 440
adb shell input keyevent 82
python -u scripts/android-vpn-fixture.py > fixture.log 2>&1 &
fixture_pid=$!
status=0
python -u scripts/android-vpn-qa.py baseline/RelayDeck-Android-x86_64.apk baseline || status=$?
echo "Baseline result: $status"
kill "$fixture_pid"
wait "$fixture_pid" || true
python -u scripts/android-vpn-fixture.py > fixture-candidate.log 2>&1 &
python -u scripts/android-vpn-qa.py candidate/RelayDeck-Android-x86_64.apk candidate
