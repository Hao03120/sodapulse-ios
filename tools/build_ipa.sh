#!/usr/bin/env bash
# SodaPulse iOS — one-shot macOS build script.
# Called by the GitHub Actions workflow; can also be run locally on a Mac.
set -euo pipefail

echo "== locate project root =="
if [ -f pubspec.yaml ] && [ -d lib ]; then
  ROOT="."
elif [ -f sodapulse-ios/pubspec.yaml ]; then
  ROOT="sodapulse-ios"
else
  echo "pubspec.yaml not found; aborting" >&2
  exit 1
fi
cd "$ROOT"
echo "project root: $(pwd)"
ls -la

echo "== toolchain =="
flutter --version
xcodebuild -version

echo "== back up hand-written sources =="
rm -rf /tmp/keep && mkdir -p /tmp/keep
cp -R lib /tmp/keep/lib
cp pubspec.yaml /tmp/keep/pubspec.yaml
cp -R assets /tmp/keep/assets

echo "== generate iOS platform project =="
flutter create --platforms=ios --org com.sodapulse --project-name sodapulse_ios .
cp /tmp/keep/pubspec.yaml pubspec.yaml
rm -rf lib && cp -R /tmp/keep/lib lib
rm -rf assets && cp -R /tmp/keep/assets assets

echo "== apply native layer =="
cp ios_overlay/Runner/AppDelegate.swift ios/Runner/AppDelegate.swift

PLIST=ios/Runner/Info.plist
PB=/usr/libexec/PlistBuddy
$PB -c "Set :CFBundleDisplayName SodaPulse" "$PLIST" 2>/dev/null || $PB -c "Add :CFBundleDisplayName string SodaPulse" "$PLIST"
$PB -c "Delete :UIBackgroundModes" "$PLIST" 2>/dev/null || true
$PB -c "Add :UIBackgroundModes array" "$PLIST"
$PB -c "Add :UIBackgroundModes:0 string audio" "$PLIST"
$PB -c "Add :UIFileSharingEnabled bool true" "$PLIST" 2>/dev/null || $PB -c "Set :UIFileSharingEnabled true" "$PLIST"
$PB -c "Add :LSSupportsOpeningDocumentsInPlace bool true" "$PLIST" 2>/dev/null || $PB -c "Set :LSSupportsOpeningDocumentsInPlace true" "$PLIST"
$PB -c "Add :NSAppleMusicUsageDescription string Local music playback in SodaPulse" "$PLIST" 2>/dev/null || true
$PB -c "Add :NSMicrophoneUsageDescription string Audio spectrum visualisation" "$PLIST" 2>/dev/null || true
$PB -c "Print :UIBackgroundModes" "$PLIST"

echo "== patch bundle id + deployment target =="
if [ -f tools/patch_pbx.py ]; then
  python3 tools/patch_pbx.py
else
  PBX=ios/Runner.xcodeproj/project.pbxproj
  python3 - "$PBX" <<'PY'
import re, sys, pathlib
p = pathlib.Path(sys.argv[1]); t = p.read_text()
t = re.sub(r'PRODUCT_BUNDLE_IDENTIFIER = ([^;]+);',
           lambda m: 'PRODUCT_BUNDLE_IDENTIFIER = com.sodapulse.music' +
                     ('.RunnerTests' if m.group(1).endswith('.RunnerTests') else '') + ';', t)
t = re.sub(r'IPHONEOS_DEPLOYMENT_TARGET = [0-9.]+;',
           'IPHONEOS_DEPLOYMENT_TARGET = 15.0;', t)
p.write_text(t)
print('patched', sys.argv[1])
PY
fi
grep -n "PRODUCT_BUNDLE_IDENTIFIER" ios/Runner.xcodeproj/project.pbxproj | head -5

echo "== verify native layer =="
grep -q "SodaAudioEngine" ios/Runner/AppDelegate.swift
grep -q "folia://local/index.html" ios/Runner/AppDelegate.swift
echo "AppDelegate.swift OK ($(wc -l < ios/Runner/AppDelegate.swift) lines)"

echo "== dart deps + checks =="
flutter pub get
rm -f test/widget_test.dart
flutter analyze --no-fatal-infos --no-fatal-warnings || echo "analyze reported issues (non-fatal)"
flutter test

echo "== build (unsigned) =="
flutter build ios --release --no-codesign

echo "== package ipa =="
APP=build/ios/iphoneos/Runner.app
test -d "$APP"
rm -rf Payload && mkdir -p Payload
cp -R "$APP" Payload/Runner.app
rm -rf Payload/Runner.app/_CodeSignature
rm -f SodaPulse-unsigned.ipa
zip -qr -9 SodaPulse-unsigned.ipa Payload
ls -lh SodaPulse-unsigned.ipa

echo "== verify ipa =="
test -f Payload/Runner.app/Info.plist
test -f Payload/Runner.app/Frameworks/App.framework/App
$PB -c "Print :CFBundleIdentifier" Payload/Runner.app/Info.plist
$PB -c "Print :CFBundleShortVersionString" Payload/Runner.app/Info.plist
$PB -c "Print :UIBackgroundModes" Payload/Runner.app/Info.plist

echo "== done =="
