#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
sdk=$(./sparkle.sh)
version=$(cat VERSION)
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
APP=CursorTrail.app
target="$tmp/$APP/Contents"
mkdir -p "$target/"{MacOS,Frameworks,Resources}
bin="$target/MacOS/CursorTrail"
ditto --noextattr --noqtn "$sdk/Sparkle.framework" "$target/Frameworks/Sparkle.framework"
cp "$sdk/LICENSE" "$target/Resources/Sparkle-LICENSE.txt"
compile(){
  xcrun swiftc -O -swift-version 5 -target "$1-apple-macos14.0" main.swift Motion.swift Profiles.swift Palette.swift Updates.swift IdleRestart.swift \
    -F "$sdk" -framework Sparkle -Xlinker -rpath -Xlinker '@executable_path/../Frameworks' -o "$tmp/CursorTrail-$1"
}
if [[ ${1:-} == --universal ]]; then
  compile arm64
  compile x86_64
  lipo -create "$tmp/CursorTrail-arm64" "$tmp/CursorTrail-x86_64" -output "$bin"
else
  compile "$(uname -m)"
  cp "$tmp/CursorTrail-$(uname -m)" "$bin"
fi
cat > "$target/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>local.cursortrail</string>
  <key>CFBundleName</key><string>CursorTrail</string>
  <key>CFBundleExecutable</key><string>CursorTrail</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$version</string>
  <key>LSUIElement</key><true/>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHumanReadableCopyright</key><string>Made by mdrzn</string>
  <key>SUFeedURL</key><string>https://github.com/mdrzn/cursor-trail/releases/latest/download/appcast.xml</string>
  <key>SUPublicEDKey</key><string>4qyjrmB/hvGbJRIGfP1XLN/ml6jcTsv59HZtw1dF1TI=</string>
  <key>SURequireSignedFeed</key><true/>
  <key>SUVerifyUpdateBeforeExtraction</key><true/>
  <key>SUEnableAutomaticChecks</key><true/>
  <key>SUAutomaticallyUpdate</key><true/>
  <key>SUScheduledCheckInterval</key><integer>86400</integer>
</dict></plist>
PLIST
codesign --force -s - "$tmp/$APP"
codesign --verify --deep --strict "$tmp/$APP"
if [[ ${1:-} == --universal ]]; then
  (cd "$tmp"; zip -qryX CursorTrail.zip "$APP")
  mv "$tmp/CursorTrail.zip" CursorTrail.zip
fi
if [[ -e $APP ]]; then mv "$APP" "$tmp/old.app"; fi
mv "$tmp/$APP" "$APP" || { mv "$tmp/old.app" "$APP"; exit 1; }
echo "Built $APP $version ($(lipo -archs "$APP/Contents/MacOS/CursorTrail"))"
