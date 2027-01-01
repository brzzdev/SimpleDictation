#!/bin/zsh
set -e
cd "${0:h}"
identity=${IDENTITY:?a Developer ID Application signing identity}
bundle() {
  local name=$1 entitlements=$2
  local app=build/$name.app
  rm -rf "$app"; mkdir -p "$app/Contents/MacOS"
  swiftc -swift-version 5 -O -target arm64-apple-macos27.0 "$name.swift" -o "$app/Contents/MacOS/$name"
  cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>$name</string>
<key>CFBundleIdentifier</key><string>${bundleID:-me.brzz.SimpleDictation.$name}</string>
<key>CFBundleName</key><string>$name</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>27.0</string>
<key>LSUIElement</key><true/>
<key>NSAudioCaptureUsageDescription</key><string>SimpleDictation listens for other apps that are playing, so it can pause them while you speak.</string>
<key>NSMicrophoneUsageDescription</key><string>SimpleDictation uses the microphone to hear what you say.</string>
</dict></plist>
PLIST
  local extra=(); [[ -n $entitlements ]] && extra=(--entitlements "$entitlements")
  codesign --force --options runtime --timestamp=none -s $identity $extra "$app"
  codesign --verify --strict "$app"
}
cat > sandbox.entitlements <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>com.apple.security.app-sandbox</key><true/>
<key>com.apple.security.device.audio-input</key><true/>
</dict></plist>
PLIST
bundleID=org.alphatest.player; cp FakePlayer.swift Alpha.swift; bundle Alpha
bundleID=net.example.beta; cp FakePlayer.swift Beta.swift; bundle Beta; unset bundleID; rm Alpha.swift Beta.swift
rm -rf build/PauseProbeOpen.app; bundle PauseProbe; mv build/PauseProbe.app build/PauseProbeOpen.app
bundle PauseProbe sandbox.entitlements
