#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
xcrun swiftc -swift-version 6 -warnings-as-errors Sources/{Artwork,Controls,Settings}.swift \
    Tools/RenderControls.swift -o .build/render-controls
.build/render-controls
