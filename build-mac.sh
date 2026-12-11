#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
mkdir -p build out
xcodebuild -version
xcrun clang --version
xcrun --sdk iphoneos --show-sdk-version
C=(-target arm64e-apple-ios15.0 -isysroot "$SDK" -fobjc-arc -fblocks -O2 -Wall -Wextra -Werror)
xcrun clang "${C[@]}" MemTrimCore.m -framework Foundation -o build/memtrim-rewrite
xcrun clang "${C[@]}" -dynamiclib MemTrimSpringBoard.m -framework Foundation -framework UIKit -install_name @rpath/MemTrimRewrite.dylib -o build/MemTrimRewrite.dylib
for file in build/memtrim-rewrite build/MemTrimRewrite.dylib; do
 codesign --force --sign - "$file"
 codesign --verify --strict --verbose=2 "$file"
 xcrun otool -hv "$file"
 xcrun otool -L "$file"
done
python3 package.py
