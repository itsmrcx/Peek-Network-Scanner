#!/bin/bash
# Runs the PeekCore test suite on macOS using only the Command Line Tools.
#
# Why not `swift test`? The Command Line Tools bundle on some Macs ships SwiftPM without a
# usable XCTest.framework, so `swift test` cannot link. This script compiles the same PeekCore
# sources and the same PeekTests files directly with swiftc, against a tiny XCTest-compatible
# shim (Tools/TestShim) that runs the tests and exits non-zero on failure.
#
# On a Mac with full Xcode you can simply run `swift test` in this folder instead.
set -euo pipefail
cd "$(dirname "$0")/.."

SDK="$(xcrun --show-sdk-path)"
TARGET="arm64-apple-macos14.0"
BUILD="build/selftest"
rm -rf "$BUILD"
mkdir -p "$BUILD"

echo "==> Building PeekCore"
swiftc -emit-module -emit-library -module-name PeekCore -enable-testing \
  -swift-version 5 -sdk "$SDK" -target "$TARGET" \
  -emit-module-path "$BUILD/PeekCore.swiftmodule" -o "$BUILD/libPeekCore.dylib" \
  Peek/Core/*.swift

echo "==> Building the XCTest shim"
swiftc -emit-module -emit-library -module-name XCTest \
  -swift-version 5 -sdk "$SDK" -target "$TARGET" \
  -emit-module-path "$BUILD/XCTest.swiftmodule" -o "$BUILD/libXCTest.dylib" \
  Tools/TestShim/XCTestShim.swift

echo "==> Generating test runner"
python3 Tools/generate-test-runner.py PeekTests > "$BUILD/main.swift"

echo "==> Building tests"
swiftc -swift-version 5 -sdk "$SDK" -target "$TARGET" \
  -I "$BUILD" -L "$BUILD" -lPeekCore -lXCTest \
  -Xlinker -rpath -Xlinker @executable_path \
  PeekTests/*.swift "$BUILD/main.swift" -o "$BUILD/PeekSelfTest"

echo "==> Running tests"
"$BUILD/PeekSelfTest"
