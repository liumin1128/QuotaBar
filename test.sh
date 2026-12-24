#!/bin/bash
# Compile and run the dependency-free parser/config tests.
set -euo pipefail
cd "$(dirname "$0")"

ARCH="$(uname -m)"
MIN_MACOS="26.0"
mkdir -p build

swiftc \
  -swift-version 5 \
  -target "${ARCH}-apple-macosx${MIN_MACOS}" \
  Sources/QuotaModels.swift \
  Sources/QuotaConfig.swift \
  Sources/QuotaAPI.swift \
  Tests/main.swift \
  -o build/QuotaBarTests

./build/QuotaBarTests
