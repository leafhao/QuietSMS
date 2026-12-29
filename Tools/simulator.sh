#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
udid="${SIMULATOR_ID:-$(xcrun simctl list devices available -j | /usr/bin/python3 -c 'import json,sys; devices = [d for r in json.load(sys.stdin)["devices"].values() for d in r if d["name"].startswith("iPhone")]; print(next((d for d in devices if d["state"]=="Booted"), devices[0])["udid"])')}"
if ! xcrun simctl list devices booted | grep -q "$udid"; then xcrun simctl boot "$udid"; fi
xcodebuild -scheme QuietSMS -project QuietSMS.xcodeproj -destination "platform=iOS Simulator,id=$udid" -configuration Debug -derivedDataPath build/dd -parallel-testing-enabled NO "${1:-build}"
if [[ ${1:-build} == build ]]; then
  xcrun simctl install "$udid" build/dd/Build/Products/Debug-iphonesimulator/QuietSMS.app
  xcrun simctl launch --terminate-running-process "$udid" com.longfeihao.quietsms -AppleLanguages '(zh-Hans)' -AppleLocale zh_CN
fi
