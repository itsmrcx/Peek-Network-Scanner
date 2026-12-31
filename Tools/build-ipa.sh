#!/bin/bash
# Builds an unsigned Peek .ipa for sideloading (AltStore, Sideloadly, Apple Configurator, etc).
#
# Needs a full Xcode with the iOS SDK (not only Command Line Tools). On a Mac with Xcode simply run:
#   bash Tools/build-ipa.sh
# The .ipa lands in build/ipa/Peek-unsigned.ipa. Sideloading tools re-sign it with your own Apple ID.
#
# GitHub Actions does the same thing on a hosted Mac; see .github/workflows/build-ipa.yml.
set -euo pipefail
cd "$(dirname "$0")/.."

BUILD_DIR="$(pwd)/build/ipa"
ARCHIVE="$BUILD_DIR/Peek.xcarchive"
PAYLOAD="$BUILD_DIR/Payload"
OUT="${1:-$BUILD_DIR/Peek-unsigned.ipa}"

if ! xcrun --sdk iphoneos --show-sdk-path >/dev/null 2>&1; then
  echo "Xcode complet cu SDK iOS nu este instalat pe acest Mac." >&2
  echo "Instaleaza Xcode din App Store, ruleaza 'sudo xcode-select -s /Applications/Xcode.app' si incearca din nou." >&2
  exit 1
fi

echo "==> Xcode: $(xcodebuild -version | head -1) · iOS SDK $(xcrun --sdk iphoneos --show-sdk-version)"
rm -rf "$ARCHIVE" "$PAYLOAD"
mkdir -p "$BUILD_DIR"

echo "==> Arhivare Release pentru dispozitive iOS (fara semnare)"
xcodebuild \
  -project Peek.xcodeproj \
  -scheme Peek \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -archivePath "$ARCHIVE" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  DEVELOPMENT_TEAM="" \
  archive

APP="$ARCHIVE/Products/Applications/Peek.app"
if [ ! -d "$APP" ]; then
  echo "Arhiva nu contine Peek.app: $APP" >&2
  exit 1
fi

echo "==> Impachetare .ipa"
mkdir -p "$PAYLOAD"
cp -R "$APP" "$PAYLOAD/Peek.app"

# Best-effort ad-hoc signature, the same shape as the earlier test build. Sideloading tools replace it.
codesign --force --sign - --timestamp=none "$PAYLOAD/Peek.app" >/dev/null 2>&1 || true

rm -f "$OUT"
(cd "$BUILD_DIR" && zip -qry "$OUT" Payload)

echo "==> Gata: $OUT"
ls -lh "$OUT"
