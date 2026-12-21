#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$(uname -s)" != Darwin ]]; then
  echo 'This build requires macOS and the Xcode iPhoneOS SDK.' >&2
  exit 2
fi
mkdir -p build
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
xcrun --sdk iphoneos clang --version
xcrun --sdk iphoneos clang \
  -isysroot "$SDK" -target arm64-apple-ios12.0 \
  -fobjc-arc -fblocks -O2 -Wall -Wextra \
  -Wno-unused-parameter -Werror=implicit-function-declaration \
  -dynamiclib -framework UIKit -framework Foundation -framework QuartzCore -framework LocalAuthentication \
  -install_name '@rpath/GorillaGlass.dylib' \
  Sources/GGConfig.m Sources/GGTheme.m Sources/GGSettings.m Sources/GGEntry.m Sources/GGPrivacy.m Sources/GGNativeBridge.m \
  -o build/GorillaGlass.dylib
xcrun --sdk iphoneos otool -L build/GorillaGlass.dylib
python3 -m unittest discover -s tests -v
python3 scripts/check_module.py build/GorillaGlass.dylib

