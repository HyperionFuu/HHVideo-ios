#!/usr/bin/env bash
# 把 xcodebuild 产出的 .app 打成未签名 IPA（Payload 结构）
set -euo pipefail

cd "$(dirname "$0")/.."

APP_PATH="${1:-build/Build/Products/Release-iphoneos/HHVideo.app}"
OUT_DIR="out"
IPA="$OUT_DIR/HHVideo-unsigned.ipa"

if [ ! -d "$APP_PATH" ]; then
  echo "找不到 $APP_PATH，构建是不是没跑成功？"
  exit 1
fi

rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR/Payload"
cp -R "$APP_PATH" "$OUT_DIR/Payload/"

# 去掉可能残留的签名，避免重签时冲突
rm -rf "$OUT_DIR/Payload/HHVideo.app/_CodeSignature" || true
rm -f "$OUT_DIR/Payload/HHVideo.app/embedded.mobileprovision" || true

( cd "$OUT_DIR" && zip -qry "$(basename "$IPA")" Payload )

echo "OK -> $IPA"
ls -lh "$IPA"