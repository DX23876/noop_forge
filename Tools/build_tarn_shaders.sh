#!/bin/sh
# Builds the Tarn scene's Metal libraries from Scenery/scene.metal and notes the source they were built from, so that
# neither a CI runner nor someone building from source needs the Metal toolchain. Run after changing the shader;
# Tools/test_tarn_shaders.py fails when the libraries are older than the source.
set -eu
cd "$(dirname "$0")/.."
xcrun -sdk iphoneos metal -std=ios-metal2.4 -mios-version-min=17.0 -O2 -o Scenery/lib/tarn-ios.metallib Scenery/scene.metal
xcrun -sdk iphonesimulator metal -std=ios-metal2.4 -mios-simulator-version-min=17.0 -O2 -o Scenery/lib/tarn-sim.metallib Scenery/scene.metal
shasum -a 256 Scenery/scene.metal | cut -d' ' -f1 > Scenery/lib/scene.sha256
