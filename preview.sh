#!/bin/bash
# Render offline design previews of the popover from fixed snapshots.
# No network, no credentials, no running app.
set -euo pipefail
cd "$(dirname "$0")"

ARCH="$(uname -m)"
mkdir -p build
swiftc \
  -swift-version 5 \
  -parse-as-library \
  -target "${ARCH}-apple-macosx26.0" \
  Sources/QuotaModels.swift \
  Sources/QuotaConfig.swift \
  Sources/QuotaAPI.swift \
  Sources/QuotaStore.swift \
  Sources/UIHelpers.swift \
  Sources/StatusBarRings.swift \
  Sources/PopoverViewController.swift \
  Sources/SettingsWindowController.swift \
  Tools/Preview.swift \
  -o build/QuotaBarPreview

./build/QuotaBarPreview --out "${1:-build/preview}"
