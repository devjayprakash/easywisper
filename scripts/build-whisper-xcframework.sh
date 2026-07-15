#!/usr/bin/env bash
#
# Builds a Metal-enabled whisper.cpp static xcframework into Frameworks/whisper.xcframework.
# Run once (or when bumping the whisper.cpp version). Requires full Xcode + cmake.
#
#   brew install cmake
#   ./scripts/build-whisper-xcframework.sh
#
set -euo pipefail

WHISPER_TAG="v1.9.1"
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d)"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

echo "▸ Cloning whisper.cpp $WHISPER_TAG"
git clone --depth 1 --branch "$WHISPER_TAG" https://github.com/ggml-org/whisper.cpp.git "$WORK/whisper.cpp"

echo "▸ Configuring (Metal, embedded shader library, static)"
cmake -S "$WORK/whisper.cpp" -B "$WORK/whisper.cpp/build" \
  -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_SHARED_LIBS=OFF \
  -DGGML_METAL=ON -DGGML_METAL_EMBED_LIBRARY=ON \
  -DGGML_ACCELERATE=ON -DGGML_BLAS=OFF \
  -DWHISPER_BUILD_EXAMPLES=OFF -DWHISPER_BUILD_TESTS=OFF -DWHISPER_BUILD_SERVER=OFF \
  -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0 \
  -DCMAKE_POLICY_VERSION_MINIMUM=3.5

echo "▸ Building static libraries"
cmake --build "$WORK/whisper.cpp/build" --config Release -j

BUILD="$WORK/whisper.cpp/build"
INC="$WORK/whisper.cpp"
STAGE="$WORK/xcf"
mkdir -p "$STAGE/headers"

echo "▸ Combining static libraries"
libtool -static -o "$STAGE/libwhisper_combined.a" \
  "$BUILD/src/libwhisper.a" \
  "$BUILD/ggml/src/libggml.a" \
  "$BUILD/ggml/src/libggml-base.a" \
  "$BUILD/ggml/src/libggml-cpu.a" \
  "$BUILD/ggml/src/ggml-metal/libggml-metal.a"

echo "▸ Staging headers + module map"
cp "$INC/include/whisper.h" "$STAGE/headers/"
cp "$INC/ggml/include/ggml.h" \
   "$INC/ggml/include/ggml-cpu.h" \
   "$INC/ggml/include/ggml-backend.h" \
   "$INC/ggml/include/ggml-alloc.h" "$STAGE/headers/"
cat > "$STAGE/headers/module.modulemap" <<'EOF'
module CWhisper {
    header "whisper.h"
    header "ggml.h"
    header "ggml-cpu.h"
    header "ggml-backend.h"
    header "ggml-alloc.h"
    export *
}
EOF

echo "▸ Creating xcframework"
rm -rf "$REPO_ROOT/Frameworks/whisper.xcframework"
mkdir -p "$REPO_ROOT/Frameworks"
xcodebuild -create-xcframework \
  -library "$STAGE/libwhisper_combined.a" \
  -headers "$STAGE/headers" \
  -output "$REPO_ROOT/Frameworks/whisper.xcframework"

rm -rf "$WORK"
echo "✓ Frameworks/whisper.xcframework ($WHISPER_TAG, Metal)"
