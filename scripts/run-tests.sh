#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

TESTING_PLUGIN_DIR="/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing"

if [[ -d "$TESTING_PLUGIN_DIR" ]]; then
    swift test --disable-xctest --enable-swift-testing \
        -Xswiftc -plugin-path -Xswiftc "$TESTING_PLUGIN_DIR"
else
    swift test
fi
