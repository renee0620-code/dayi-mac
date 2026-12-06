#!/bin/bash
# 編譯 → 打包成 build/DaYi.app → 簽名（ad-hoc）。用法：./build.sh   （./build.sh test 只跑引擎測試）
set -euo pipefail
cd "$(dirname "$0")"

swiftc -O Sources/Engine.swift Tests/main.swift -o build-test.tmp
./build-test.tmp && rm -f build-test.tmp
[ "${1:-}" = "test" ] && exit 0

APP=build/DaYi.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -target "$(uname -m)-apple-macos12.0" Sources/*.swift -o "$APP/Contents/MacOS/DaYi" \
  -framework Cocoa -framework InputMethodKit -framework Carbon
cp Resources/Info.plist "$APP/Contents/"
cp Resources/dayi3.cin Resources/icon.tiff "$APP/Contents/Resources/"
cp -R Resources/zh-Hant.lproj Resources/en.lproj "$APP/Contents/Resources/"
codesign --force --sign - "$APP"
echo "完成：$APP"
