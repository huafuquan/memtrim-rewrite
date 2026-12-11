#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
mkdir -p build out
cc -std=c11 -Wall -Wextra -Werror test-plan.c -o build/test-plan
build/test-plan
cc -std=c11 -Wall -Wextra -Werror test-round.c -o build/test-round
build/test-round
cc -std=c11 -Wall -Wextra -Werror -fsanitize=address,undefined test-round.c -o build/test-round-sanitized
# Apple runner lacks LeakSanitizer; ASan/UBSan still check invalid releases.
ASAN_OPTIONS=detect_leaks=0 build/test-round-sanitized
xcodebuild -version
xcrun clang --version
xcrun --sdk iphoneos --show-sdk-version
C=(-target arm64e-apple-ios15.0 -isysroot "$SDK" -fobjc-arc -fblocks -O2 -Wall -Wextra -Werror)
xcrun clang "${C[@]}" MemTrimCore.m -framework Foundation -o build/memtrim-rewrite
xcrun clang "${C[@]}" -dynamiclib MemTrimSpringBoard.m -framework Foundation -framework UIKit -install_name @rpath/MemTrimRewrite.dylib -o build/MemTrimRewrite.dylib
xcrun clang "${C[@]}" -DMT_RESTRICTED_HELPER=1 MemTrimCore.m -framework Foundation -o build/memtrim-rewrite-helper
xcrun clang "${C[@]}" -bundle '-Wl,-U,_OBJC_CLASS_$_PSViewController' '-Wl,-U,_OBJC_METACLASS_$_PSViewController' MemTrimPreferences.m -framework Foundation -framework UIKit -framework CoreGraphics -o build/MemTrimPreferences
for file in build/memtrim-rewrite build/memtrim-rewrite-helper build/MemTrimRewrite.dylib build/MemTrimPreferences; do
 if [[ "$file" == build/memtrim-rewrite* ]]; then
  codesign --force --sign - --entitlements Executable.entitlements "$file"
  codesign --display --entitlements :- "$file"
 else
  codesign --force --sign - "$file"
 fi
 codesign --verify --strict --verbose=2 "$file"
 xcrun otool -hv "$file"
 xcrun otool -L "$file"
done
python3 package.py
