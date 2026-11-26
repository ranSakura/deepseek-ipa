#!/usr/bin/env bash
# 在 macOS 本机构建未签名 IPA。需要：Xcode、XcodeGen（brew install xcodegen）。
set -euo pipefail

cd "$(dirname "$0")/.."

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "缺少 XcodeGen，请先执行：brew install xcodegen" >&2
  exit 1
fi

xcodegen generate

xcodebuild \
  -project DeepSeekShell.xcodeproj \
  -scheme DeepSeekShell \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO \
  build

APP="build/Build/Products/Release-iphoneos/DeepSeek.app"
if [ ! -d "$APP" ]; then
  echo "构建产物不存在：$APP" >&2
  exit 1
fi

rm -rf Payload DeepSeek.ipa
mkdir -p Payload
cp -R "$APP" Payload/
zip -qry DeepSeek.ipa Payload
echo "已生成：$(pwd)/DeepSeek.ipa"
