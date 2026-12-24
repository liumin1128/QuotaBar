#!/bin/bash
# End-to-end live API check using the app's own URLSession client and parsers.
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
  Tools/probe.swift \
  -o build/QuotaBarProbe

./build/QuotaBarProbe
