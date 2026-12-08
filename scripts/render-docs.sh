#!/bin/bash
# 產生 docs/panel.png 與 docs/settings.png（用本機目前的設定與狀態，離屏繪製，不需操作螢幕）
set -euo pipefail
cd "$(dirname "$0")/.."
TMP=$(mktemp -d)
sed 's/^@main$//' Sources/SplashBar/App.swift > "$TMP/App.swift"
swiftc -O -o "$TMP/render" "$TMP/App.swift" $(ls Sources/SplashBar/*.swift | grep -v App.swift) scripts/render-docs/main.swift
"$TMP/render" docs
rm -rf "$TMP"
