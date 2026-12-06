#!/bin/bash
# 安裝到 ~/Library/Input Methods 並啟用。用法：./install.sh
set -euo pipefail
cd "$(dirname "$0")"
[ -d build/DaYi.app ] || ./build.sh
DEST="$HOME/Library/Input Methods"
mkdir -p "$DEST"
pkill -x DaYi 2>/dev/null || true
sleep 0.5
rm -rf "$DEST/DaYi.app"
cp -R build/DaYi.app "$DEST/DaYi.app"
xattr -dr com.apple.quarantine "$DEST/DaYi.app" 2>/dev/null || true
"$DEST/DaYi.app/Contents/MacOS/DaYi" --enable
echo "已安裝。第一次安裝請先登出再登入，再到「系統設定 → 鍵盤 → 輸入方式 → 編輯 → ＋ → 繁體中文 → 大易」加入。"
