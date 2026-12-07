#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CORE_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
ROOT_DIR="$(cd "$CORE_DIR/.." && pwd)"

ARCH=""
OUT_DIR="$ROOT_DIR/macos/Resources"
MIHOMO_VERSION="v1.19.34"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --arch)
      ARCH="${2:-}"
      shift 2
      ;;
    --out)
      OUT_DIR="${2:-}"
      shift 2
      ;;
    --version)
      MIHOMO_VERSION="${2:-}"
      shift 2
      ;;
    -h|--help)
      echo "Usage: $0 [--arch arm64|amd64|universal] [--out <dir>] [--version <vX.Y.Z>]"
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 2
      ;;
  esac
done

if [[ -z "$ARCH" ]]; then
  HOST_ARCH="$(uname -m)"
  if [[ "$HOST_ARCH" == "arm64" || "$HOST_ARCH" == "aarch64" ]]; then
    ARCH="arm64"
  else
    ARCH="amd64"
  fi
fi

mkdir -p "$OUT_DIR"
BUILD_TIME="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
LDFLAGS="-s -w -buildid= -X github.com/metacubex/mihomo/constant.Version=$MIHOMO_VERSION -X github.com/metacubex/mihomo/constant.BuildTime=$BUILD_TIME"

build_arch() {
  local target_arch="$1"
  local dest="$2"
  echo "Building pomelo-core (darwin/$target_arch, mihomo $MIHOMO_VERSION) -> $dest"
  (
    cd "$CORE_DIR"
    GOOS=darwin GOARCH="$target_arch" CGO_ENABLED=0 \
      go build -tags "with_gvisor,no_tailscale,no_zerotier,no_easytier" -trimpath -ldflags "$LDFLAGS" -o "$dest" ./cmd/pomelo-core
  )
}

OUT_BIN="$OUT_DIR/pomelo-core"

if [[ "$ARCH" == "universal" ]]; then
  TMP_DIR="$(mktemp -d)"
  trap 'rm -rf "$TMP_DIR"' EXIT
  build_arch arm64 "$TMP_DIR/pomelo-core-arm64"
  build_arch amd64 "$TMP_DIR/pomelo-core-amd64"
  lipo -create -output "$OUT_BIN" "$TMP_DIR/pomelo-core-arm64" "$TMP_DIR/pomelo-core-amd64"
  chmod +x "$OUT_BIN"
  echo "Created universal binary: $(lipo -info "$OUT_BIN")"
else
  build_arch "$ARCH" "$OUT_BIN"
  chmod +x "$OUT_BIN"
fi

echo "Done: $OUT_BIN"
