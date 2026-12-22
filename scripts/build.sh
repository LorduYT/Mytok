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
WALLTOK_CLANG_VERSION="$(xcrun --sdk iphoneos clang --version)"
printf '%s\n' "$WALLTOK_CLANG_VERSION"
if [[ "$WALLTOK_CLANG_VERSION" != *"Apple clang"* ]]; then
  echo 'This release requires the Apple Clang and linker selected by Xcode.' >&2
  exit 2
fi
xcrun --sdk iphoneos --find ld
sources=(GGConfig GGTheme GGSettings GGEntry GGPrivacy GGNativeBridge GGWalltok GGGuide STStreaks STWelcome STComments STNotificationArchive)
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
  -dynamiclib -framework UIKit -framework Foundation -framework CoreGraphics -framework QuartzCore -framework LocalAuthentication -framework AVFoundation -framework UserNotifications \
  -install_name '@rpath/GorillaGlass.dylib' \
  -Wl,-headerpad,0x4000 \
  "${objects[@]}" \
  -o build/GorillaGlass.dylib
stage="inspect linked dependencies"
printf '\nBUILD_STAGE: %s\n' "$stage"
xcrun --sdk iphoneos otool -L build/GorillaGlass.dylib
stage="Python isolated tests"
printf '\nBUILD_STAGE: %s\n' "$stage"
python3 -m unittest discover -s tests -v
stage="Isolated UI logic checks"
printf '\nBUILD_STAGE: %s\n' "$stage"
xcrun --sdk macosx clang -std=c11 -Wall -Wextra -Werror tests/test_ui_logic.c -o build/ui-logic-tests
./build/ui-logic-tests
stage="Mach-O module structure check"
printf '\nBUILD_STAGE: %s\n' "$stage"
python3 scripts/check_module.py build/GorillaGlass.dylib
stage="Apple codesign module signing"
printf '\nBUILD_STAGE: %s\n' "$stage"
WALLTOK_CODESIGN_ALLOCATE="$(xcrun --sdk iphoneos --find codesign_allocate)"
CODESIGN_ALLOCATE="$WALLTOK_CODESIGN_ALLOCATE" /usr/bin/codesign \
  --force --sign - --timestamp=none --identifier com.walltok.module \
  build/GorillaGlass.dylib
stage="Apple codesign strict verification"
printf '\nBUILD_STAGE: %s\n' "$stage"
/usr/bin/codesign --verify --strict --verbose=4 build/GorillaGlass.dylib
/usr/bin/codesign --display --verbose=4 build/GorillaGlass.dylib \
  > build/module-signing-report.txt 2>&1
cat build/module-signing-report.txt
python3 scripts/check_module.py build/GorillaGlass.dylib
printf '\nBUILD_OK: Apple module signing and strict verification passed; developer-identity signing and device behavior not tested.\n'

