#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CORE_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
ROOT_DIR="$(cd "${CORE_DIR}/.." && pwd)"
OUT_DIR="${ROOT_DIR}/ios/Frameworks"

mkdir -p "${OUT_DIR}"

if ! command -v gomobile >/dev/null 2>&1; then
  echo "gomobile not found. Installing golang.org/x/mobile/cmd/gomobile..."
  go install golang.org/x/mobile/cmd/gomobile@latest
  go install golang.org/x/mobile/cmd/gobind@latest
  export PATH="$(go env GOPATH)/bin:${PATH}"
  gomobile init
fi

MIHOMO_VERSION="${MIHOMO_VERSION:-v1.19.34}"
BUILD_TIME="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
LDFLAGS="-s -w -X github.com/metacubex/mihomo/constant.Version=${MIHOMO_VERSION} -X github.com/metacubex/mihomo/constant.BuildTime=${BUILD_TIME}"

echo "Building MihomoCore iOS XCFramework (${MIHOMO_VERSION})..."
cd "${CORE_DIR}"
gomobile bind \
  -v \
  -target=ios \
  -iosversion=15.0 \
  -tags="with_gvisor" \
  -prefix="Pomelo" \
  -ldflags="${LDFLAGS}" \
  -o "${OUT_DIR}/MihomoCore.xcframework" \
  .

echo "Done -> ${OUT_DIR}/MihomoCore.xcframework"
