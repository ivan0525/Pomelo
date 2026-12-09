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
ANDROID_TARGETS="${ANDROID_TARGETS:-android/arm64,android/amd64}"
BUILD_TIME="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
export CGO_LDFLAGS="${CGO_LDFLAGS:+$CGO_LDFLAGS }-Wl,-z,max-page-size=16384"
LDFLAGS="-s -w -buildid= -X github.com/metacubex/mihomo/constant.Version=${MIHOMO_VERSION} -X github.com/metacubex/mihomo/constant.BuildTime=${BUILD_TIME} -extldflags=-Wl,-z,max-page-size=16384"

echo "Building MihomoCore Android AAR (${MIHOMO_VERSION}, targets=${ANDROID_TARGETS})..."
cd "${CORE_DIR}"
gomobile bind \
  -v \
  -trimpath \
  -target="${ANDROID_TARGETS}" \
  -androidapi=24 \
  -tags="with_gvisor,cmfa,no_tailscale,no_zerotier,no_easytier" \
  -javapkg="com.pomelo.core" \
  -ldflags="${LDFLAGS}" \
  -o "${OUT_DIR}/mihomo-core.aar" \
  .

READELF_BIN=""
if [[ -n "${ANDROID_NDK_HOME:-}" ]]; then
  READELF_BIN="$(ls -1 "${ANDROID_NDK_HOME}"/toolchains/llvm/prebuilt/*/bin/llvm-readelf 2>/dev/null | sort -V | tail -n 1 || true)"
fi
if [[ -z "${READELF_BIN}" ]]; then
  READELF_BIN="$(command -v llvm-readelf || command -v readelf || true)"
fi
if [[ -z "${READELF_BIN}" ]]; then
  echo "Error: llvm-readelf or readelf not found to verify 16 KB ELF alignment." >&2
  exit 1
fi

VERIFY_TMP="$(mktemp -d)"
trap 'rm -rf "${VERIFY_TMP}"' EXIT

for abi in arm64-v8a x86_64; do
  unzip -q -o "${OUT_DIR}/mihomo-core.aar" "jni/${abi}/libgojni.so" -d "${VERIFY_TMP}" 2>/dev/null || true
  SO_FILE="${VERIFY_TMP}/jni/${abi}/libgojni.so"
  if [[ ! -f "${SO_FILE}" ]]; then
    continue
  fi
  LOAD_ALIGNS="$("${READELF_BIN}" -lW "${SO_FILE}" | awk '$1 == "LOAD" { print $NF }')"
  if [[ -z "${LOAD_ALIGNS}" ]]; then
    echo "Error: No PT_LOAD segments found in ${abi}/libgojni.so." >&2
    exit 1
  fi
  for align_hex in ${LOAD_ALIGNS}; do
    align_dec=$((align_hex))
    if (( align_dec < 16384 || align_dec % 16384 != 0 )); then
      echo "Error: ${abi}/libgojni.so LOAD segment alignment ${align_hex} (${align_dec}) is not 16 KB aligned!" >&2
      exit 1
    fi
  done
  echo "Verified 16 KB ELF alignment for ${abi}/libgojni.so ($(echo ${LOAD_ALIGNS}))"
done

echo "Done -> ${OUT_DIR}/mihomo-core.aar"
