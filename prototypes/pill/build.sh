#!/usr/bin/env bash
# Builds .build/PillLab.app. `./build.sh run` also opens it.
set -euo pipefail
cd "$(dirname "$0")"
model=".model/parakeet.gguf"
checksum="4b50b6dd862bf6e346929aaf4f5eaacec003bfa3f56462d6c874b41ef2f38795"
if [ ! -f "$model" ]; then
	mkdir -p .model
	curl -fL --retry 3 -o "$model.part" "https://huggingface.co/handy-computer/parakeet-unified-en-0.6b-gguf/resolve/843b1b175ace04f5a89d379c79e2518c0d065b25/parakeet-unified-en-0.6b-Q8_0.gguf"
	echo "$checksum  $model.part" | shasum -a 256 -c -
	mv "$model.part" "$model"
fi

swift build -c release
bin="$(swift build -c release --show-bin-path)"
app=".build/PillLab.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Frameworks"
cp "$bin/PillLab" "$app/Contents/MacOS/"
ditto "$bin/CTranscribe.framework" "$app/Contents/Frameworks/CTranscribe.framework"

plist="$app/Contents/Info.plist"
plutil -create xml1 "$plist"
for pair in "CFBundleExecutable=PillLab" "CFBundleIdentifier=dev.brzz.PillLab" "CFBundleName=PillLab" \
	"CFBundlePackageType=APPL" "CFBundleShortVersionString=0.1" "CFBundleVersion=1" "LSMinimumSystemVersion=27.0" \
	"ModelPath=$PWD/$model" "NSMicrophoneUsageDescription=The Pill prototype shows how loud you are and what you said."; do
	plutil -insert "${pair%%=*}" -string "${pair#*=}" "$plist"
done
plutil -insert LSUIElement -bool true "$plist"

identity="$(security find-identity -v -p codesigning | grep -F "Developer ID Application" | awk 'NR == 1 {print $2}')"
codesign --force --sign "${identity:--}" "$app/Contents/Frameworks/CTranscribe.framework"
codesign --force --sign "${identity:--}" "$app"
if [ "${1:-}" = run ]; then open "$app"; fi
