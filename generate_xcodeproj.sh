#!/bin/bash
set -e
if ! command -v xcodegen >/dev/null 2>&1; then
  echo "请先安装 XcodeGen：brew install xcodegen"
  exit 1
fi
cd "$(dirname "$0")"
xcodegen generate
echo "已生成 AijuNativeStudioIOS.xcodeproj，可直接用 Xcode 打开。"
open AijuNativeStudioIOS.xcodeproj
