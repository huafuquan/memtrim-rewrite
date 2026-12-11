#!/bin/sh
set -eu
cd "$(dirname "$0")"
SDK=${SDK:-/opt/theos-sdks-src/iPhoneOS16.5.sdk}
CC=${CC:-clang}
mkdir -p build
for arch in arm64 arm64e; do
  "$CC" -target "$arch-apple-ios15.0" -isysroot "$SDK" -fobjc-arc -fblocks -O2 -Wall -Wextra -Werror -fuse-ld=lld --ld-path=/usr/bin/ld64.lld MemTrimCore.m -framework Foundation -o "build/memtrim-rewrite.$arch"
  "$CC" -target "$arch-apple-ios15.0" -isysroot "$SDK" -fobjc-arc -fblocks -O2 -Wall -Wextra -Werror -fuse-ld=lld --ld-path=/usr/bin/ld64.lld -dynamiclib MemTrimSpringBoard.m -framework UIKit -framework Foundation -install_name @rpath/MemTrimRewrite.dylib -o "build/MemTrimRewrite.$arch.dylib"
done
