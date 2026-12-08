#!/bin/bash
# 打包 release：dist/SplashBar-<版本>.zip（arm64、ad-hoc 簽章，未經 Apple 公證）
set -euo pipefail
cd "$(dirname "$0")/.."
./build.sh --no-install
VER=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' build/SplashBar.app/Contents/Info.plist)
mkdir -p dist
ditto -c -k --norsrc --noextattr --keepParent build/SplashBar.app "dist/SplashBar-$VER.zip"
shasum -a 256 "dist/SplashBar-$VER.zip"
