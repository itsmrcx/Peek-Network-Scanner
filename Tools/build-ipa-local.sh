#!/bin/bash
# Builds an unsigned Peek .ipa WITHOUT Xcode.
#
# It uses the Swift compiler from the macOS Command Line Tools, a standalone iPhoneOS SDK
# (e.g. iPhoneOS18.6.sdk from github.com/xybp888/iOS-SDKs) and a small copy of the toolchain's
# Swift resource folder. It needs to run as arm64; on a Mac with an x86 Homebrew bash use:
#
#   arch -arm64 /bin/bash Tools/build-ipa-local.sh
#
# Environment:
#   PEEK_IOS_SDK=/path/to/iPhoneOS18.6.sdk
#   PEEK_SWIFT_RESOURCE_DIR=/path/to/swift-resource-dir   (optional; created automatically if missing)
#
# The .ipa lands in build/ipa/Peek-unsigned.ipa and installs with Sideloadly / AltStore.
set -euo pipefail
cd "$(dirname "$0")/.."
# Keep every temporary file (compiler caches, work folders) inside this project folder.
export TMPDIR="$(pwd)/tmp"
mkdir -p "$TMPDIR"

SDK="${PEEK_IOS_SDK:-${1:-}}"
if [ -z "$SDK" ] || [ ! -d "$SDK/System/Library/Frameworks/UIKit.framework" ]; then
  echo "Lipseste SDK-ul iOS. Ruleaza: PEEK_IOS_SDK=/cale/iPhoneOS18.6.sdk arch -arm64 /bin/bash Tools/build-ipa-local.sh" >&2
  exit 1
fi

OUT_DIR="$(pwd)/build/ipa"
WORK="$OUT_DIR/work"
APP="$WORK/Payload/Peek.app"
OUT="$OUT_DIR/Peek-unsigned.ipa"
MIN_OS="17.0"
BUNDLE_ID="ro.smardoi.peek"
SDK_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :Version' "$SDK/SDKSettings.plist" 2>/dev/null || echo 18.6)"

rm -rf "$WORK"
mkdir -p "$APP" "$OUT_DIR"

# Work around a duplicate module map in the Command Line Tools: the compiler needs a resource
# folder whose ../include/swift has no module.modulemap.
if [ -z "${PEEK_SWIFT_RESOURCE_DIR:-}" ]; then
  CLT_USR="/Library/Developer/CommandLineTools/usr"
  TC="$OUT_DIR/toolchain/usr"
  PEEK_SWIFT_RESOURCE_DIR="$TC/lib/swift"
  rm -rf "$OUT_DIR/toolchain"
  mkdir -p "$TC/lib" "$TC/include"
  cp -R "$CLT_USR/lib/swift" "$PEEK_SWIFT_RESOURCE_DIR"
  cp -R "$CLT_USR/include/swift" "$TC/include/swift"
  rm -f "$TC/include/swift/module.modulemap"
  ln -sfn "$CLT_USR/lib/clang" "$TC/lib/clang"
fi

# The standalone iPhoneOS 18.6 SDK is missing net/route.h, which NetworkInfo.swift needs for
# PF_ROUTE / NET_RT_DUMP. Add the header and its module map entry from the Mac SDK when missing.
SDK_INCLUDE="$SDK/usr/include"
MAC_SDK="${PEEK_MACOS_SDK:-/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk}"
if [ ! -f "$SDK_INCLUDE/net/route.h" ] && [ -f "$MAC_SDK/usr/include/net/route.h" ]; then
  cp "$MAC_SDK/usr/include/net/route.h" "$SDK_INCLUDE/net/route.h"
  if [ -f "$SDK_INCLUDE/net.modulemap" ] && ! grep -q 'module route' "$SDK_INCLUDE/net.modulemap"; then
    python3 - "$SDK_INCLUDE/net.modulemap" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read().rstrip()
if 'module route' not in s and s.endswith('}'):
    at = s.rfind('}')
    s = s[:at] + '\n  module route {\n    header "net/route.h"\n    export *\n  }\n' + s[at:] + '\n'
    open(p, 'w').write(s)
PY
  fi
fi

echo "==> Compilare Swift (SDK $SDK_VERSION, iOS $MIN_OS+, arm64)"
SOURCES=()
while IFS= read -r f; do SOURCES+=("$f"); done < <(find Peek -name '*.swift' | sort)
swiftc \
  -resource-dir "$PEEK_SWIFT_RESOURCE_DIR" \
  -sdk "$SDK" \
  -target "arm64-apple-ios$MIN_OS" \
  -swift-version 5 \
  -module-name Peek \
  -parse-as-library \
  -O \
  -whole-module-optimization \
  -emit-object \
  -o "$WORK/Peek.o" \
  "${SOURCES[@]}"

# The public standalone SDK stubs for Charts.framework and libswiftNetwork.dylib are incomplete:
# they omit the Swift symbols of those Swift libraries. Add only the symbols this binary references.
# Every symbol must stay with its real owner: Charts symbols belong to Charts.framework, while the
# Network overlay belongs to libswiftNetwork.dylib. Mixing them up produces an .ipa that installs
# but closes immediately at launch, because dyld cannot find the symbol in the wrong library.
echo "==> Simboluri Charts / Network lipsa din stub-urile SDK-ului"
nm -u "$WORK/Peek.o" | awk '{print $NF}' | grep -E '_\$s.*6Charts' | sort -u > "$WORK/charts_missing.txt" || true
nm -u "$WORK/Peek.o" | awk '{print $NF}' | grep -E '_\$s7Network' | sort -u > "$WORK/network_missing.txt" || true
python3 - "$WORK/charts_missing.txt" "$SDK/System/Library/Frameworks/Charts.framework/Charts.tbd" \
           "$WORK/network_missing.txt" "$SDK/usr/lib/swift/libswiftNetwork.tbd" <<'PY'
import sys
charts = [l.strip() for l in open(sys.argv[1]) if l.strip()]
network = [l.strip() for l in open(sys.argv[3]) if l.strip()]

def add_charts(path, symbols):
    if not symbols:
        return 0
    s = open(path).read()
    fresh = [sym for sym in symbols if sym not in s]
    if not fresh:
        return 0
    exports_at = s.index('exports:')
    sym_at = s.find('symbols:', exports_at)
    if sym_at == -1:
        raise SystemExit(f"no symbols list in {path}")
    close_at = s.index(']', sym_at)
    add = ',\n                            ' + ',\n                            '.join(fresh)
    s = s[:close_at].rstrip() + add + '\n                          ' + s[close_at:]
    open(path, 'w').write(s)
    return len(fresh)

def write_network_stub(path, symbols):
    # A small TBD v4 stub for the real /usr/lib/swift/libswiftNetwork.dylib. It keeps the
    # Network.framework re-export and adds only the Swift overlay symbols this binary needs.
    if not symbols:
        return 0
    syms = ',\n               '.join("'%s'" % sym for sym in symbols)
    out = f"""--- !tapi-tbd
tbd-version: 4
targets: [ armv7-ios, armv7s-ios, arm64-ios, arm64e-ios ]
install-name: '/usr/lib/swift/libswiftNetwork.dylib'
current-version: 4277.140.33
compatibility-version: 1
reexported-libraries:
  - targets: [ armv7-ios, armv7s-ios, arm64-ios, arm64e-ios ]
    libraries: [ '/System/Library/Frameworks/Network.framework/Network' ]
exports:
  - targets: [ armv7-ios, armv7s-ios, arm64-ios, arm64e-ios ]
    symbols: [ {syms} ]
...
"""
    open(path, 'w').write(out)
    return len(symbols)

c = add_charts(sys.argv[2], charts)
n = write_network_stub(sys.argv[4], network)
print(f"    Charts.framework: {c} simboluri, libswiftNetwork.dylib: {n} simboluri")
PY

echo "==> Link"
# Link with clang directly: the clang shim used by swiftc ignores "--sysroot <dir>" on this
# Command Line Tools build, while -isysroot is honoured and selects the iPhoneOS SDK stubs.
# -lswiftNetwork is the Swift Network overlay (the standard dependency used on iOS 17-26 too).
# -lswiftCoreFoundation must come before CoreGraphics: CGFloat's type metadata now lives in
# libswiftCoreFoundation.dylib, and the standalone 18.6 CoreGraphics.tbd wrongly claims it.
# On iOS 27 CoreGraphics no longer exports it, so binding it there would also crash at launch.
CLANG="/Library/Developer/CommandLineTools/usr/bin/clang"
"$CLANG" \
  -target "arm64-apple-ios$MIN_OS" \
  -isysroot "$SDK" \
  -L "$SDK/usr/lib/swift" \
  -Wl,-rpath,/usr/lib/swift \
  -Wl,-dead_strip \
  -o "$APP/Peek" \
  "$WORK/Peek.o" \
  -L "$SDK/usr/lib/swift" \
  -lswiftCoreFoundation \
  -lswiftNetwork

echo "==> Resurse: fonturi, iconite, logo"
cp Peek/Fonts/*.ttf "$APP/"

ICON_SRC="Peek/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
for spec in "20@2x:40" "20@3x:60" "29:29" "29@2x:58" "29@3x:87" "40:40" "40@2x:80" "40@3x:120" "60@2x:120" "60@3x:180" "76:76" "76@2x:152" "83.5@2x:167"; do
  name="${spec%%:*}"; px="${spec##*:}"
  sips -z "$px" "$px" "$ICON_SRC" --out "$APP/Icon-$name.png" >/dev/null
done
cp "$ICON_SRC" "$APP/AppIcon-512@2x.png"

# In-app eye mark from peekmyip.com, used by PeekEyeMark in the header, Settings and About.
# Without actool the asset catalogue is not compiled into the IPA, so copy the template PNG to the root.
cp Peek/Assets.xcassets/PeekEyeMark.imageset/peek-eye-mark.png "$APP/PeekEyeMark.png"

echo "==> Info.plist"
PL="$APP/Info.plist"
cp Peek/Info.plist "$PL"
PB=/usr/libexec/PlistBuddy
$PB -c "Set :CFBundleExecutable Peek" "$PL"
$PB -c "Set :CFBundleIdentifier $BUNDLE_ID" "$PL"
$PB -c "Set :CFBundleName Peek" "$PL"
$PB -c "Add :MinimumOSVersion string $MIN_OS" "$PL" 2>/dev/null || $PB -c "Set :MinimumOSVersion $MIN_OS" "$PL"
$PB -c "Delete :UILaunchScreen:UIColorName" "$PL" 2>/dev/null || true
$PB -c "Add :DTPlatformName string iphoneos" "$PL" 2>/dev/null || $PB -c "Set :DTPlatformName iphoneos" "$PL"
$PB -c "Add :DTPlatformVersion string $SDK_VERSION" "$PL" 2>/dev/null || $PB -c "Set :DTPlatformVersion $SDK_VERSION" "$PL"
$PB -c "Add :DTSDKName string iphoneos$SDK_VERSION" "$PL" 2>/dev/null || $PB -c "Set :DTSDKName iphoneos$SDK_VERSION" "$PL"
$PB -c "Add :CFBundleSupportedPlatforms array" "$PL" 2>/dev/null || true
$PB -c "Add :CFBundleSupportedPlatforms:0 string iPhoneOS" "$PL" 2>/dev/null || true
$PB -c "Add :CFBundleIcons dict" "$PL" 2>/dev/null || true
$PB -c "Add :CFBundleIcons:CFBundlePrimaryIcon dict" "$PL" 2>/dev/null || true
$PB -c "Add :CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconFiles array" "$PL" 2>/dev/null || true
i=0
for icon in Icon-60@2x.png Icon-60@3x.png Icon-40@2x.png Icon-40@3x.png Icon-29@2x.png Icon-29@3x.png; do
  $PB -c "Add :CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconFiles:$i string $icon" "$PL" 2>/dev/null || true
  i=$((i+1))
done

echo "==> Semnatura adhoc si ambalare .ipa"
codesign --force --sign - --timestamp=none "$APP" >/dev/null 2>&1 || true
rm -f "$OUT"
(cd "$WORK" && zip -qry "$OUT" Payload)

echo "==> Gata: $OUT"
ls -lh "$OUT"
