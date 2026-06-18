#!/bin/bash
# Build ThorVG.xcframework (static) for iOS device + simulator + macOS.
#
# Pinned to the ThorVG tag below. Tuned options:
#   - engines=cpu          (ThorVG 1.0 renamed the `sw` engine → `cpu`)
#   - bindings=capi, loaders=lottie,ttf,png,jpg (Lottie + fonts + embedded
#     raster image assets), savers/tools off
#   - threads=false        (synchronous; avoids OpenMP linking under SwiftPM)
#   - extra=               (no lottie expression engine — opt in by adding
#                           lottie_exp if you need Lottie expressions)
#
# Usage:
#   THORVG_SRC=/path/to/thorvg ./scripts/build_frameworks.sh   # use a local checkout
#   ./scripts/build_frameworks.sh                              # else clone the pinned tag
# Output: ThorVG.xcframework at the repo root (gitignored).
set -euo pipefail

THORVG_TAG="v1.0.6"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT/build"
THORVG_DIR="${THORVG_SRC:-$BUILD_DIR/thorvg}"
OUTPUT_DIR="$ROOT/ThorVG.xcframework"

command -v meson >/dev/null || { echo "meson missing: brew install meson"; exit 1; }
command -v ninja >/dev/null || { echo "ninja missing: brew install ninja"; exit 1; }

rm -rf "$BUILD_DIR"; mkdir -p "$BUILD_DIR"
if [ -z "${THORVG_SRC:-}" ]; then
  git clone --depth 1 --branch "$THORVG_TAG" https://github.com/thorvg/thorvg "$THORVG_DIR"
fi

IPHONEOS_SDK=$(xcrun --show-sdk-path --sdk iphoneos)
IPHONESIMULATOR_SDK=$(xcrun --show-sdk-path --sdk iphonesimulator)
XCODE_DEV=$(xcode-select -p)

BASE_OPTS=(
  -Ddefault_library=static
  -Dengines=cpu
  -Dloaders=lottie,ttf,png,jpg
  -Dsavers=
  -Dbindings=capi
  -Dtools=
  -Dtests=false
  -Dlog=false
  -Dextra=
  -Dthreads=false
  -Dbuildtype=release
  -Dstrip=true
)

cross_file() { # arch sdk platform out
  local triple
  [ "$3" = iphonesimulator ] && triple="$1-apple-ios13.0-simulator" || triple="$1-apple-ios13.0"
  cat > "$4" <<EOF
[binaries]
cpp = ['clang++', '-target', '$triple', '-isysroot', '$2']
ar = 'ar'
strip = 'strip'
[properties]
root = '$XCODE_DEV'
has_function_printf = true
[host_machine]
system = 'darwin'
subsystem = 'ios'
kernel = 'xnu'
cpu_family = 'aarch64'
cpu = 'aarch64'
endian = 'little'
EOF
}

build() { # arch platform sdk simd
  local out="$BUILD_DIR/$2-$1"
  echo ">>> build $2 $1"
  if [ "$2" = macosx ]; then
    meson setup "$out" "$THORVG_DIR" "${BASE_OPTS[@]}" -Dsimd="$4" \
      -Dcpp_args="-arch $1" -Dcpp_link_args="-arch $1"
  else
    local cf="$BUILD_DIR/cross-$2-$1.txt"; cross_file "$1" "$3" "$2" "$cf"
    meson setup "$out" "$THORVG_DIR" "${BASE_OPTS[@]}" -Dsimd=false --cross-file="$cf"
  fi
  meson compile -C "$out"
}

build arm64  macosx          ""                     true
build x86_64 macosx          ""                     false
build arm64  iphoneos        "$IPHONEOS_SDK"        false
build arm64  iphonesimulator "$IPHONESIMULATOR_SDK" false

# ThorVG 1.0 emits a versioned static lib: src/libthorvg-1.a
LIB="src/libthorvg-1.a"
rm -rf "$OUTPUT_DIR"; mkdir -p "$OUTPUT_DIR"
make_slice() { # slice-dir lib-path
  mkdir -p "$1/Headers"
  cp "$2" "$1/libthorvg.a"
  cp "$THORVG_DIR/src/bindings/capi/thorvg_capi.h" "$1/Headers/"
  printf 'module ThorVG {\n    header "thorvg_capi.h"\n    export *\n}\n' > "$1/Headers/module.modulemap"
}
lipo -create "$BUILD_DIR/macosx-arm64/$LIB" "$BUILD_DIR/macosx-x86_64/$LIB" -output "$BUILD_DIR/macos-fat.a"
make_slice "$OUTPUT_DIR/macos-arm64_x86_64"         "$BUILD_DIR/macos-fat.a"
make_slice "$OUTPUT_DIR/ios-arm64"                  "$BUILD_DIR/iphoneos-arm64/$LIB"
make_slice "$OUTPUT_DIR/ios-arm64_x86_64-simulator" "$BUILD_DIR/iphonesimulator-arm64/$LIB"

cat > "$OUTPUT_DIR/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>AvailableLibraries</key>
  <array>
    <dict><key>LibraryIdentifier</key><string>macos-arm64_x86_64</string><key>LibraryPath</key><string>libthorvg.a</string><key>HeadersPath</key><string>Headers</string><key>SupportedArchitectures</key><array><string>arm64</string><string>x86_64</string></array><key>SupportedPlatform</key><string>macos</string></dict>
    <dict><key>LibraryIdentifier</key><string>ios-arm64</string><key>LibraryPath</key><string>libthorvg.a</string><key>HeadersPath</key><string>Headers</string><key>SupportedArchitectures</key><array><string>arm64</string></array><key>SupportedPlatform</key><string>ios</string></dict>
    <dict><key>LibraryIdentifier</key><string>ios-arm64_x86_64-simulator</string><key>LibraryPath</key><string>libthorvg.a</string><key>HeadersPath</key><string>Headers</string><key>SupportedArchitectures</key><array><string>arm64</string></array><key>SupportedPlatform</key><string>ios</string><key>SupportedPlatformVariant</key><string>simulator</string></dict>
  </array>
  <key>CFBundlePackageType</key><string>XFWK</string>
  <key>XCFrameworkFormatVersion</key><string>1.0</string>
</dict>
</plist>
EOF

echo "OK → $OUTPUT_DIR (ThorVG $THORVG_TAG)"
