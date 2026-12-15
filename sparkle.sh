#!/bin/bash
# Print the path to the pinned SDK. Validate the archive before extraction.
set -euo pipefail
version=2.11.0
sha=34940e60a4f8a0b1c3bcbb8a6ecc15a0708b55d0b667e9a3bfc732df354bb89e
cache="$HOME/Library/Caches/CursorTrail-Sparkle/$version"
mkdir -p "$cache"
cd "$cache"
if ! echo "$sha  sdk.tar.xz" | shasum -a 256 -c - >/dev/null 2>&1; then
    curl --retry 2 -fLsS "https://github.com/sparkle-project/Sparkle/releases/download/$version/Sparkle-$version.tar.xz" -o sdk.tar.xz
    echo "$sha  sdk.tar.xz" | shasum -a 256 -c - >&2
fi
if [[ ! -x SDK/bin/generate_appcast || ! -f SDK/Sparkle.framework/Sparkle ]]; then
    mkdir -p SDK
    tar -xf sdk.tar.xz -C SDK
fi
echo "$cache/SDK"
