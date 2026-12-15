#!/bin/bash
# Builds and runs the WiggleroomCore tests with swiftc directly, without SwiftPM or Xcode's
# build system. Useful where those can't write their temp files (a sandboxed shell).
# Normal use: `swift test --package-path Packages/WiggleroomCore` (that's what CI runs).
#
# Usage: Packages/WiggleroomCore/run-tests-direct.sh [extra arguments for the test runner]
# Env:   WIGGLEROOM_BUILD_DIR (default ~/Library/Caches/Wiggleroom-build)
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
B="${WIGGLEROOM_BUILD_DIR:-$HOME/Library/Caches/Wiggleroom-build}/direct-tests"
mkdir -p "$B"
DEV="$(xcode-select -p)"
PLAT="$DEV/Platforms/MacOSX.platform/Developer"
TC="$DEV/Toolchains/XcodeDefault.xctoolchain"
SWIFTC="$TC/usr/bin/swiftc"; [ -x "$SWIFTC" ] || SWIFTC=swiftc
SDK="$PLAT/SDKs/MacOSX.sdk"
export TMPDIR="$B/tmp"; mkdir -p "$TMPDIR"
COMMON=(-swift-version 6 -sdk "$SDK" -module-cache-path "$B/modcache" -target "$(uname -m)-apple-macos14.0"
        -F "$PLAT/Library/Frameworks" -I "$PLAT/usr/lib" -L "$PLAT/usr/lib"
        -plugin-path "$TC/usr/lib/swift/host/plugins/testing" -plugin-path "$PLAT/usr/lib/swift/host/plugins"
        -plugin-path "$TC/usr/lib/swift/host/plugins")

# The library, built for testing.
"$SWIFTC" "${COMMON[@]}" -Onone -parse-as-library -enable-testing -emit-library -static -emit-module -module-name WiggleroomCore \
  -emit-module-path "$B/WiggleroomCore.swiftmodule" "$HERE"/Sources/WiggleroomCore/*.swift -o "$B/libWiggleroomCore.a"

# The SwiftUI cards and the windows, for the window layout tests.
"$SWIFTC" "${COMMON[@]}" -Onone -parse-as-library -emit-library -static -emit-module -module-name WiggleroomUI -I "$B" \
  -emit-module-path "$B/WiggleroomUI.swiftmodule" "$HERE"/Sources/WiggleroomUI/*.swift -o "$B/libWiggleroomUI.a"
"$SWIFTC" "${COMMON[@]}" -Onone -parse-as-library -emit-library -static -emit-module -module-name WiggleroomWindows -I "$B" \
  -emit-module-path "$B/WiggleroomWindows.swiftmodule" "$HERE"/Sources/WiggleroomWindows/*.swift -o "$B/libWiggleroomWindows.a"

# The real command, built the way it ships (optimized), for the end-to-end tests.
"$SWIFTC" "${COMMON[@]}" -O -I "$B" -L "$B" -lWiggleroomCore -module-name wiggleroom_statusline \
  "$HERE"/Sources/wiggleroom-statusline/main.swift -o "$B/wiggleroom-statusline"

cat > "$B/runner.swift" <<'SWIFT'
import Foundation
import Testing
@main struct Runner { static func main() async { exit(await Testing.__swiftPMEntryPoint()) } }
SWIFT
"$SWIFTC" "${COMMON[@]}" -Onone -parse-as-library -I "$B" -L "$B" -lWiggleroomCore -lWiggleroomUI -lWiggleroomWindows -module-name WiggleroomCoreTests \
  -Xlinker -rpath -Xlinker "$PLAT/Library/Frameworks" -Xlinker -rpath -Xlinker "$PLAT/usr/lib" \
  "$HERE"/Tests/WiggleroomCoreTests/*.swift "$HERE"/Tests/StatuslineTests/*.swift "$HERE"/Tests/WindowLayoutTests/*.swift "$B/runner.swift" -o "$B/wiggleroom-core-tests"
# A run that crashed can't clean up after itself. Whatever is left in this script's own temp
# folder goes now (the compiler is done with it), so an old run can't fail this one.
find "$TMPDIR" -mindepth 1 -maxdepth 1 -exec chmod -R u+rwx {} + 2>/dev/null || true
find "$TMPDIR" -mindepth 1 -maxdepth 1 -exec rm -rf {} + 2>/dev/null || true
STATUS=0
WIGGLEROOM_TEST_TMP="$TMPDIR" WIGGLEROOM_STATUSLINE_BIN="$B/wiggleroom-statusline" "$B/wiggleroom-core-tests" "$@" || STATUS=$?
# Every test deletes the folders it made. A stand-in Wiggleroom.app left on the disk gets
# registered by macOS and can show up as a duplicate widget, so a leftover fails the run.
"$HERE/../../scripts/check-test-leftovers.sh" "$TMPDIR" || { [ "$STATUS" -ne 0 ] || STATUS=1; }
exit "$STATUS"
