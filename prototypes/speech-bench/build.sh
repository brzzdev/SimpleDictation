#!/usr/bin/env bash
# Usage: build.sh <models dir> <clips dir>
set -euo pipefail
models="$(cd "$1" && pwd)"
clips="$(cd "$2" && pwd)"
cd "$(dirname "$0")"
fingerprint="$(security find-identity -v -p codesigning | grep -F "Developer ID Application" |
	grep -F "(${TUIST_DEVELOPMENT_TEAM:?})" | awk 'NR == 1 {print $2}')"

swift build -c release
bin="$(swift build -c release --show-bin-path)"
app=".build/SpeechBench.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Frameworks" "$app/Contents/Resources"
cp "$bin/SpeechBench" "$app/Contents/MacOS/"
ditto "$bin/CTranscribe.framework" "$app/Contents/Frameworks/CTranscribe.framework"
cp -c "$models"/*.gguf "$clips"/*.wav "$app/Contents/Resources/"

plist="$app/Contents/Info.plist"
plutil -create xml1 "$plist"
for pair in "CFBundleExecutable=SpeechBench" "CFBundleIdentifier=dev.brzz.SpeechBench" \
	"CFBundleName=SpeechBench" "CFBundlePackageType=APPL" "CFBundleShortVersionString=0.1" \
	"CFBundleVersion=1" "LSMinimumSystemVersion=27.0"; do
	plutil -insert "${pair%%=*}" -string "${pair#*=}" "$plist"
done

codesign --force --options runtime --timestamp --sign "$fingerprint" "$app/Contents/Frameworks/CTranscribe.framework"
codesign --force --options runtime --timestamp --sign "$fingerprint" --entitlements SpeechBench.entitlements "$app"
codesign --verify --deep --strict "$app"
codesign -d --entitlements - "$app"
