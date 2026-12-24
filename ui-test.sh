#!/bin/bash
# Render live AppKit snapshots + exercise actual button targets.
# Requires the configured local keys and network access.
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
  Tests/UIHarness.swift \
  -o build/QuotaBarUIHarness

# Avoid a stale headless process from an earlier debug launch.
pkill -x QuotaBar 2>/dev/null || true
./build/QuotaBarUIHarness --out "${1:-build/ui}"
