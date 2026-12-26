#!/bin/bash
# PocketForge / TendiesMaker + Lara beta — сборка .ipa на macOS (deployment target iOS 17+).
# Usage: ./scripts/build-v35-lara.sh [Debug|Release]
set -euo pipefail
CONFIG="${1:-Release}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
command -v xcodebuild >/dev/null || { echo "Нужен macOS с Xcode"; exit 1; }
[ -f project.yml ] || { echo "Не найден project.yml в корне репозитория"; exit 1; }
if command -v xcodegen >/dev/null; then
  xcodegen generate --spec project.yml
else
  echo "xcodegen не найден (brew install xcodegen): используется существующий TendiesMaker.xcodeproj, если он есть"
fi
[ -d TendiesMaker.xcodeproj ] || { echo "Нет TendiesMaker.xcodeproj: установите xcodegen"; exit 1; }
# libxpf/libgrabkernel2 встраиваются в Frameworks скриптом из project.yml только для iphoneos.
[ -f TendiesMaker/lib/libxpf.dylib ] && [ -f TendiesMaker/lib/libgrabkernel2.dylib ] || {
  echo "Не найдены TendiesMaker/lib/*.dylib"; exit 1; }
xcodebuild -project TendiesMaker.xcodeproj -scheme TendiesMaker \
  -configuration "$CONFIG" -destination 'generic/platform=iOS' -sdk iphoneos \
  -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" ARCHS=arm64 build
APP="$(find build/Build/Products -maxdepth 3 -name 'TendiesMaker.app' -print -quit)"
[ -n "$APP" ] || { echo "TendiesMaker.app не найден"; exit 1; }
rm -rf build/Payload && mkdir -p build/Payload
cp -R "$APP" build/Payload/
(cd build && rm -f "TendiesMaker-Lara-$CONFIG.ipa" && zip -qry "TendiesMaker-Lara-$CONFIG.ipa" Payload)
echo "Готово: $ROOT/build/TendiesMaker-Lara-$CONFIG.ipa"
