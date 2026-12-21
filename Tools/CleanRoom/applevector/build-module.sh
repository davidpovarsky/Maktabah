#!/bin/bash
# Build an independently importable Swift module for optional app integration.
set -euo pipefail
: "${APPLE_VECTOR_BUILD:?Set private build output directory}"
a=$(cd "$(dirname "$0")" && pwd)
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$APPLE_VECTOR_BUILD/tokenizer}"
platform=${APPLE_VECTOR_PLATFORM:-macosx}
module="$APPLE_VECTOR_BUILD/module"
cflags=()
sflags=()
rustflags=()
case "$platform" in
    macosx)
        : "${ORT_ROOT:?Set verified ARM64 macOS ONNX Runtime root}"
        headers="$ORT_ROOT/include"
        ;;
    iphonesimulator|iphoneos)
        : "${ORT_XCFRAMEWORK:?Set verified iOS ONNX Runtime XCFramework directory}"
        export IPHONEOS_DEPLOYMENT_TARGET=16.0
        if [[ "$platform" == iphonesimulator ]]; then
            triple=arm64-apple-ios16.0-simulator; rust=aarch64-apple-ios-sim; slice=ios-arm64_x86_64-simulator
        else
            triple=arm64-apple-ios16.0; rust=aarch64-apple-ios; slice=ios-arm64
        fi
        sdk=$(xcrun --sdk "$platform" --show-sdk-path)
        cflags=(-target "$triple" -isysroot "$sdk")
        sflags=(-target "$triple" -sdk "$sdk")
        rustflags=(--target "$rust")
        headers="$ORT_XCFRAMEWORK/$slice/onnxruntime.framework/Headers"
        module="$APPLE_VECTOR_BUILD/module-$platform"
        ;;
    *) echo "Unsupported SDK: $platform" >&2; exit 2 ;;
esac
mkdir -p "$module"
cargo build --locked --release ${rustflags[@]+"${rustflags[@]}"} --manifest-path "$a/tokenizer/Cargo.toml"
xcrun --sdk "$platform" clang++ ${cflags[@]+"${cflags[@]}"} -std=c++17 -O2 -I"$headers" -c "$a/bridge/Encoder.cpp" -o "$module/Encoder.o"
xcrun --sdk "$platform" swiftc ${sflags[@]+"${sflags[@]}"} -O -swift-version 5 -module-name MaktabahVector \
    -module-cache-path "$APPLE_VECTOR_BUILD/modules-$platform" -I "$a/bridge" -emit-library -static \
    -emit-module -emit-module-path "$module/MaktabahVector.swiftmodule" "$a/AppleVector.swift" \
    "$a/SemanticLibrary.swift" "$a/ResourceSearch.swift" "$a/InternalDictionary.swift" "$a/WikiReader.swift" "$a/WikiView.swift" "$module/Encoder.o" -o "$module/libMaktabahVector.a"
