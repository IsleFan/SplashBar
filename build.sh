#!/bin/bash
# 編譯並組成 build/SplashBar.app（ad-hoc 簽章）
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
APP=build/SplashBar.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
cp .build/release/SplashBar "$APP/Contents/MacOS/"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>local.splashbar</string>
  <key>CFBundleName</key><string>SplashBar</string>
  <key>CFBundleExecutable</key><string>SplashBar</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.1</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
echo "完成：$APP"

# 安裝到 /Applications（Launchpad／Spotlight 找得到；登入項目也指向這裡）
if [[ "${1:-}" != "--no-install" ]]; then
  pkill -x SplashBar 2>/dev/null || true
  rm -rf /Applications/SplashBar.app
  ditto "$APP" /Applications/SplashBar.app
  echo "已安裝：/Applications/SplashBar.app"
fi
