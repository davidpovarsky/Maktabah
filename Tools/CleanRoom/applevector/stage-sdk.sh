#!/bin/bash
# Prepare a toolchain-matched arm64 library and Swift module for one Apple SDK.
set -euo pipefail
: "${APPLE_VECTOR_BUILD:?Set a private build output directory}"
: "${APPLE_VECTOR_PLATFORM:?Choose iphonesimulator or iphoneos}"
: "${ORT_XCFRAMEWORK:?Set a verified ONNX Runtime 1.23.2 XCFramework directory}"
: "${MAKTABAH_VECTOR_SDK_ROOT:?Set the shared root for the optional SDK slices}"
a=$(cd "$(dirname "$0")" && pwd)
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$APPLE_VECTOR_BUILD/tokenizer}"
case "$APPLE_VECTOR_PLATFORM" in
    iphonesimulator) rust=aarch64-apple-ios-sim; ort=ios-arm64_x86_64-simulator ;;
    iphoneos) rust=aarch64-apple-ios; ort=ios-arm64 ;;
    *) echo "Unsupported SDK: $APPLE_VECTOR_PLATFORM" >&2; exit 2 ;;
esac
mkdir -p "$MAKTABAH_VECTOR_SDK_ROOT"
dest="$MAKTABAH_VECTOR_SDK_ROOT/$APPLE_VECTOR_PLATFORM"
[[ ! -e "$dest" ]] || { echo "Choose a new SDK root for a replacement slice" >&2; exit 1; }
bash "$a/build-module.sh"
tmp=$(mktemp -d "$MAKTABAH_VECTOR_SDK_ROOT/.staging.XXXXXXXX")
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/slice/Modules/MaktabahVectorNative" "$tmp/slice/Libraries"
cp "$a/bridge/MaktabahVector.h" "$a/bridge/module.modulemap" "$tmp/slice/Modules/MaktabahVectorNative/"
module="$APPLE_VECTOR_BUILD/module-$APPLE_VECTOR_PLATFORM"
cp "$module/MaktabahVector.swiftmodule" "$module/MaktabahVector.swiftdoc" "$tmp/slice/Modules/"
binary="$ORT_XCFRAMEWORK/$ort/onnxruntime.framework/onnxruntime"
if [[ "$(xcrun lipo -archs "$binary")" == arm64 ]]; then
    thin="$binary"
else
    thin="$tmp/ort.a"
    xcrun lipo "$binary" -thin arm64 -output "$thin"
fi
xcrun libtool -static -no_warning_for_no_symbols -o "$tmp/slice/Libraries/libMaktabahVector.a" \
    "$module/libMaktabahVector.a" "$CARGO_TARGET_DIR/$rust/release/libmaktabah_query_tokenizer.a" "$thin"
(cd "$tmp/slice"
    xcodebuild -version > toolchain.txt
    xcrun swiftc -version >> toolchain.txt
    shasum -a 256 Modules/MaktabahVector.swiftmodule Modules/MaktabahVectorNative/* Libraries/libMaktabahVector.a > SHA256SUMS)
mv "$tmp/slice" "$dest"
echo "Staged $dest"
