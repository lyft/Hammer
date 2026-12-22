#!/bin/bash
# Builds the agent as a dynamic library for the simulator, which the hammer tool loads into apps that link
# no agent. Release.yml puts it in the tool; a tool built from a checkout takes it from HAMMER_AGENT_LIBRARY.
# Usage: scripts/build-agent-library.sh <output.dylib>
set -euo pipefail

output="${1:?Usage: $0 <output.dylib>}"
cd "$(dirname "$0")/.."
sdk="$(xcrun --sdk iphonesimulator --show-sdk-path)"

slices=()
for arch in arm64 x86_64; do
    build=(swift build -c release --product HammerAgentLoader --sdk "$sdk"
           --triple "$arch-apple-ios17.0-simulator" --scratch-path ".build/agent-library/$arch")
    "${build[@]}"
    slices+=("$("${build[@]}" --show-bin-path)/libHammerAgentLoader.dylib")
done

lipo -create "${slices[@]}" -output "$output"
strip -x "$output"
# Apple silicon only loads signed code, and stripping invalidates the linker's signature
codesign --force --sign - "$output"
