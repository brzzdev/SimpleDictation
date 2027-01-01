#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
build="${1:-1}"
fingerprint="$(security find-identity -v -p codesigning | grep -F "Developer ID Application" |
	grep -F "(${TUIST_DEVELOPMENT_TEAM:?})" | awk 'NR == 1 {print $2}')"
rm -rf .build && mkdir -p .build

make_app() {
	local name="$1" id="$2" source="$3"
	shift 3
	local app=".build/$name.app"
	mkdir -p "$app/Contents/MacOS"
	swiftc -swift-version 5 -O -target arm64-apple-macos27.3 "$source" -o "$app/Contents/MacOS/$name"
	plutil -create xml1 "$app/Contents/Info.plist"
	local pair
	for pair in "CFBundleExecutable=$name" "CFBundleIdentifier=$id" "CFBundleName=$name" \
		"CFBundlePackageType=APPL" "CFBundleShortVersionString=0.$build" "CFBundleVersion=$build" \
		"LSMinimumSystemVersion=27.3"; do
		plutil -insert "${pair%%=*}" -string "${pair#*=}" "$app/Contents/Info.plist"
	done
	codesign --force --options runtime --timestamp --sign "$fingerprint" "$@" "$app"
}

make_app DictationProbe dev.brzz.DictationProbe Probe/main.swift --entitlements Probe/Probe.entitlements
make_app ProbeTarget dev.brzz.DictationProbeTarget Target/main.swift

mkdir .build/upload && cp -R .build/*.app .build/upload/
ditto -c -k .build/upload .build/probe.zip
xcrun notarytool submit .build/probe.zip --keychain-profile "${NOTARY_PROFILE:?}" --wait
for app in .build/*.app; do
	xcrun stapler staple "$app"
	spctl --assess --type execute --verbose=2 "$app"
done
