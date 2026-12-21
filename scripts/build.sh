#!/bin/bash
set -Eeuo pipefail
cd "$(dirname "$0")/.."
stage="host check"
trap 'status=$?; printf "\nBUILD_FAILED: stage=%s exit=%s\n" "$stage" "$status" >&2' ERR
printf '\nBUILD_STAGE: %s\n' "$stage"
if [[ -f SOURCE_VERSION.txt ]]; then
  printf 'SOURCE_REVISION: '
  cat SOURCE_VERSION.txt
fi
if [[ "$(uname -s)" != Darwin ]]; then
  echo 'This build requires macOS and the Xcode iPhoneOS SDK.' >&2
  exit 2
fi
mkdir -p build/objects
stage="Xcode and SDK discovery"
printf '\nBUILD_STAGE: %s\n' "$stage"
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
xcodebuild -version
python3 --version
xcrun --sdk iphoneos clang --version
sources=(GGConfig GGTheme GGSettings GGEntry GGPrivacy GGNativeBridge)
objects=()
for source in "${sources[@]}"; do
  stage="compile ${source}.m"
  printf '\nBUILD_STAGE: %s\n' "$stage"
  xcrun --sdk iphoneos clang \
  -isysroot "$SDK" -target arm64-apple-ios12.0 \
  -fobjc-arc -fblocks -O2 -Wall -Wextra \
  -Wno-unused-parameter -Werror=implicit-function-declaration \
  -c "Sources/${source}.m" -o "build/objects/${source}.o"
  objects+=("build/objects/${source}.o")
done
stage="link GorillaGlass.dylib"
printf '\nBUILD_STAGE: %s\n' "$stage"
xcrun --sdk iphoneos clang \
  -isysroot "$SDK" -target arm64-apple-ios12.0 \
  -dynamiclib -framework UIKit -framework Foundation -framework CoreGraphics -framework QuartzCore -framework LocalAuthentication \
  -install_name '@rpath/GorillaGlass.dylib' \
  "${objects[@]}" \
  -o build/GorillaGlass.dylib
stage="inspect linked dependencies"
printf '\nBUILD_STAGE: %s\n' "$stage"
xcrun --sdk iphoneos otool -L build/GorillaGlass.dylib
stage="Python isolated tests"
printf '\nBUILD_STAGE: %s\n' "$stage"
python3 -m unittest discover -s tests -v
stage="Mach-O module structure check"
printf '\nBUILD_STAGE: %s\n' "$stage"
python3 scripts/check_module.py build/GorillaGlass.dylib
printf '\nBUILD_OK: module compiled, linked and structurally checked; device behavior not tested.\n'

