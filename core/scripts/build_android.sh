#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CORE_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
ROOT_DIR="$(cd "${CORE_DIR}/.." && pwd)"
OUT_DIR="${ROOT_DIR}/android/app/libs"

mkdir -p "${OUT_DIR}"

if ! command -v gomobile >/dev/null 2>&1; then
  echo "gomobile not found. Installing golang.org/x/mobile/cmd/gomobile..."
  go install golang.org/x/mobile/cmd/gomobile@latest
  go install golang.org/x/mobile/cmd/gobind@latest
  export PATH="$(go env GOPATH)/bin:${PATH}"
  gomobile init
fi

export PATH="$(go env GOPATH)/bin:${PATH}"

if [[ -z "${ANDROID_HOME:-}" ]] && [[ -d "${HOME}/Library/Android/sdk" ]]; then
  export ANDROID_HOME="${HOME}/Library/Android/sdk"
fi

if [[ -z "${ANDROID_NDK_HOME:-}" ]] && [[ -n "${ANDROID_HOME:-}" ]] && [[ -d "${ANDROID_HOME}/ndk" ]]; then
  LATEST_NDK="$(ls -1d "${ANDROID_HOME}"/ndk/* 2>/dev/null | sort -V | tail -n 1 || true)"
  if [[ -n "${LATEST_NDK}" ]]; then
    export ANDROID_NDK_HOME="${LATEST_NDK}"
  fi
fi

MIHOMO_VERSION="${MIHOMO_VERSION:-v1.19.34}"
ANDROID_TARGETS="${ANDROID_TARGETS:-android/arm64,android/arm,android/amd64}"
BUILD_TIME="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
LDFLAGS="-s -w -X github.com/metacubex/mihomo/constant.Version=${MIHOMO_VERSION} -X github.com/metacubex/mihomo/constant.BuildTime=${BUILD_TIME}"

echo "Building MihomoCore Android AAR (${MIHOMO_VERSION}, targets=${ANDROID_TARGETS})..."
cd "${CORE_DIR}"
gomobile bind \
  -v \
  -target="${ANDROID_TARGETS}" \
  -androidapi=24 \
  -tags="with_gvisor,cmfa" \
  -javapkg="com.pomelo.core" \
  -ldflags="${LDFLAGS}" \
  -o "${OUT_DIR}/mihomo-core.aar" \
  .

echo "Done -> ${OUT_DIR}/mihomo-core.aar"
