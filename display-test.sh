#!/bin/bash
# Offline checks for display switches, settings wiring and popover filtering.
# Uses a mock URLProtocol; no network, credentials or running app.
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
  Tests/DisplayTests.swift \
  -o build/QuotaBarDisplayTests

./build/QuotaBarDisplayTests
