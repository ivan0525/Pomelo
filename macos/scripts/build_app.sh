#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MACOS_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
ROOT_DIR="$(cd "$MACOS_DIR/.." && pwd)"

ARCH=""
VERSION=""
BUILD_NUMBER=""
TAG=""
CREATE_DMG="false"
SKIP_CORE_BUILD="false"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --arch)
      ARCH="${2:-}"
      shift 2
      ;;
    --version)
      VERSION="${2:-}"
      shift 2
      ;;
    --build-number)
      BUILD_NUMBER="${2:-}"
      shift 2
      ;;
    --tag)
      TAG="${2:-}"
      shift 2
      ;;
    --dmg)
      CREATE_DMG="true"
      shift 1
      ;;
    --skip-core)
      SKIP_CORE_BUILD="true"
      shift 1
      ;;
    -h|--help)
      echo "Usage: $0 [--arch arm64|amd64|universal] [--version X.Y.Z] [--tag vX.Y.Z] [--dmg] [--skip-core]"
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

# Resolve version from pubspec.yaml if not provided
if [[ -z "$VERSION" || -z "$BUILD_NUMBER" ]]; then
  PUBSPEC_VER=$(grep -E '^version:' "$ROOT_DIR/pubspec.yaml" | head -n 1 | awk '{print $2}' | tr -d '[:space:]')
  if [[ -z "$VERSION" ]]; then
    VERSION="${PUBSPEC_VER%%+*}"
  fi
  if [[ -z "$BUILD_NUMBER" ]]; then
    if [[ "$PUBSPEC_VER" == *"+"* ]]; then
      BUILD_NUMBER="${PUBSPEC_VER##*+}"
    else
      BUILD_NUMBER="1"
    fi
  fi
fi

if [[ -z "$TAG" ]]; then
  TAG="v$VERSION"
fi

echo "==> Building Pomelo.app ($TAG, build $BUILD_NUMBER, arch=$ARCH)"

# 1. Build Go pomelo-core sidecar
CORE_BIN="$MACOS_DIR/Resources/pomelo-core"
if [[ "$SKIP_CORE_BUILD" != "true" || ! -x "$CORE_BIN" ]]; then
  "$ROOT_DIR/core/scripts/build_macos.sh" --arch "$ARCH" --out "$MACOS_DIR/Resources"
fi

# 2. Build Release Swift executable
SWIFT_ARCH_FLAGS=()
if [[ "$ARCH" == "universal" ]]; then
  SWIFT_ARCH_FLAGS=(--arch arm64 --arch x86_64)
elif [[ "$ARCH" == "arm64" ]]; then
  SWIFT_ARCH_FLAGS=(--arch arm64)
else
  SWIFT_ARCH_FLAGS=(--arch x86_64)
fi

(
  cd "$MACOS_DIR"
  swift build -c release "${SWIFT_ARCH_FLAGS[@]}" -Xswiftc -Osize -Xlinker -dead_strip --product Pomelo
)
BIN_DIR="$(cd "$MACOS_DIR" && swift build -c release "${SWIFT_ARCH_FLAGS[@]}" -Xswiftc -Osize -Xlinker -dead_strip --show-bin-path)"
SWIFT_BIN="$BIN_DIR/Pomelo"

if [[ ! -x "$SWIFT_BIN" ]]; then
  echo "Error: Swift binary not found at $SWIFT_BIN" >&2
  exit 1
fi

# 3. Generate macOS HIG AppIcon.icns, custom VolumeIcon.icns & Retina DMG installer background
ICON_SRC="$ROOT_DIR/ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png"
ICNS_PATH="$MACOS_DIR/Resources/AppIcon.icns"
VOLUME_ICNS_PATH="$MACOS_DIR/Resources/VolumeIcon.icns"
ASSET_TMP="$(mktemp -d)"
MOUNTED_DEVICE=""

cleanup() {
  if [[ -n "$MOUNTED_DEVICE" ]]; then
    hdiutil detach "$MOUNTED_DEVICE" -force >/dev/null 2>&1 || true
  fi
  rm -rf "$ASSET_TMP" "${STAGING_DIR:-}" "${RW_DMG:-}"
}
trap cleanup EXIT

build_icns_from_png() {
  local src_png="$1"
  local out_icns="$2"
  local tmp_iconset
  tmp_iconset="$(mktemp -d)"
  local iconset_dir="$tmp_iconset/Icon.iconset"
  mkdir -p "$iconset_dir"
  sips -z 16 16     "$src_png" --out "$iconset_dir/icon_16x16.png" >/dev/null
  sips -z 32 32     "$src_png" --out "$iconset_dir/icon_16x16@2x.png" >/dev/null
  sips -z 32 32     "$src_png" --out "$iconset_dir/icon_32x32.png" >/dev/null
  sips -z 64 64     "$src_png" --out "$iconset_dir/icon_32x32@2x.png" >/dev/null
  sips -z 128 128   "$src_png" --out "$iconset_dir/icon_128x128.png" >/dev/null
  sips -z 256 256   "$src_png" --out "$iconset_dir/icon_128x128@2x.png" >/dev/null
  sips -z 256 256   "$src_png" --out "$iconset_dir/icon_256x256.png" >/dev/null
  sips -z 512 512   "$src_png" --out "$iconset_dir/icon_256x256@2x.png" >/dev/null
  sips -z 512 512   "$src_png" --out "$iconset_dir/icon_512x512.png" >/dev/null
  cp "$src_png"                      "$iconset_dir/icon_512x512@2x.png"
  iconutil -c icns "$iconset_dir" -o "$out_icns"
  rm -rf "$tmp_iconset"
}

mkdir -p "$MACOS_DIR/Resources"

if [[ -f "$ICON_SRC" ]]; then
  swift "$SCRIPT_DIR/generate_dmg_assets.swift" \
    --source-icon "$ICON_SRC" \
    --version "$VERSION" \
    --out-dir "$ASSET_TMP"

  build_icns_from_png "$ASSET_TMP/AppIcon-macos-1024.png" "$ICNS_PATH"
  build_icns_from_png "$ASSET_TMP/VolumeIcon-1024.png" "$VOLUME_ICNS_PATH"
  tiffutil -cathidpicheck \
    "$ASSET_TMP/background@1x.png" \
    "$ASSET_TMP/background@2x.png" \
    -out "$ASSET_TMP/background.tiff" >/dev/null
  echo "==> Generated macOS AppIcon.icns, VolumeIcon.icns, and Retina DMG wizard backdrop"
fi

# 4. Assemble .app bundle in dist/
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/Pomelo.app"
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

cp "$SWIFT_BIN" "$APP_BUNDLE/Contents/MacOS/Pomelo"
chmod +x "$APP_BUNDLE/Contents/MacOS/Pomelo"
strip -x "$APP_BUNDLE/Contents/MacOS/Pomelo"

# Stamp active macOS SDK version into LC_BUILD_VERSION so macOS 26+ enables
# full native Liquid Glass window/sidebar chrome (SwiftPM defaults to sdk 15.0).
SDK_VERSION="$(xcrun --sdk macosx --show-sdk-version 2>/dev/null || true)"
if [[ -n "$SDK_VERSION" ]] && command -v vtool >/dev/null 2>&1; then
  vtool -set-build-version macos 15.0 "$SDK_VERSION" -replace \
    -output "$APP_BUNDLE/Contents/MacOS/Pomelo" \
    "$APP_BUNDLE/Contents/MacOS/Pomelo"
  echo "==> Stamped LC_BUILD_VERSION sdk=$SDK_VERSION on Pomelo binary"
fi

cp "$CORE_BIN" "$APP_BUNDLE/Contents/Resources/pomelo-core"
chmod +x "$APP_BUNDLE/Contents/Resources/pomelo-core"

if [[ -f "$ICNS_PATH" ]]; then
  cp "$ICNS_PATH" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
fi
if [[ -f "$ROOT_DIR/assets/geo/geoip.metadb" ]]; then
  cp "$ROOT_DIR/assets/geo/geoip.metadb" "$APP_BUNDLE/Contents/Resources/geoip.metadb"
fi
if [[ -f "$ROOT_DIR/assets/geo/geosite.dat" ]]; then
  cp "$ROOT_DIR/assets/geo/geosite.dat" "$APP_BUNDLE/Contents/Resources/geosite.dat"
fi

cat > "$APP_BUNDLE/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleExecutable</key>
    <string>Pomelo</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.pomelo.macos</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Pomelo</string>
    <key>CFBundleDisplayName</key>
    <string>Pomelo</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.utilities</string>
    <key>NSAppTransportSecurity</key>
    <dict>
        <key>NSAllowsLocalNetworking</key>
        <true/>
    </dict>
    <key>CFBundleURLTypes</key>
    <array>
        <dict>
            <key>CFBundleURLName</key>
            <string>com.pomelo.clash</string>
            <key>CFBundleURLSchemes</key>
            <array>
                <string>clash</string>
                <string>mihomo</string>
            </array>
        </dict>
    </array>
</dict>
</plist>
EOF

# 5. Ad-hoc sign nested binary then outer .app
codesign --force --sign - "$APP_BUNDLE/Contents/Resources/pomelo-core"
codesign --force --deep --sign - "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"

echo "==> Packaged & verified: $APP_BUNDLE"

# 6. Optional DMG installer wizard packaging + SHA-256 manifest
if [[ "$CREATE_DMG" == "true" ]]; then
  DMG_ARCH_LABEL="$ARCH"
  if [[ "$ARCH" == "amd64" ]]; then
    DMG_ARCH_LABEL="x64"
  fi
  DMG_NAME="Pomelo-${TAG}-macos-${DMG_ARCH_LABEL}.dmg"
  DMG_PATH="$DIST_DIR/$DMG_NAME"
  STAGING_DIR="$(mktemp -d)"
  RW_DMG="$(mktemp -u /tmp/pomelo-rw-XXXXXX).dmg"

  cp -R "$APP_BUNDLE" "$STAGING_DIR/Pomelo.app"
  ln -s /Applications "$STAGING_DIR/Applications"

  if [[ -f "$ASSET_TMP/background.tiff" ]]; then
    mkdir -p "$STAGING_DIR/.background"
    cp "$ASSET_TMP/background.tiff" "$STAGING_DIR/.background/background.tiff"
  fi

  # Compute staging footprint + headroom for HFS+ .DS_Store and Finder metadata
  STAGE_MB="$(du -sm "$STAGING_DIR" | awk '{print $1}')"
  DMG_SIZE_MB=$((STAGE_MB + 48))

  if [[ -d "/Volumes/Pomelo" ]]; then
    hdiutil detach "/Volumes/Pomelo" -force >/dev/null 2>&1 || true
  fi

  rm -f "$DMG_PATH" "$RW_DMG"
  hdiutil create \
    -volname "Pomelo" \
    -srcfolder "$STAGING_DIR" \
    -fs HFS+ \
    -fsargs "-c c=64,a=16,e=16" \
    -size "${DMG_SIZE_MB}m" \
    -format UDRW \
    -ov \
    "$RW_DMG" >/dev/null

  ATTACH_OUTPUT="$(hdiutil attach -readwrite -noverify -noautoopen "$RW_DMG")"
  MOUNTED_DEVICE="$(printf '%s\n' "$ATTACH_OUTPUT" | awk -F'\t' '/\/Volumes\// {print $1; exit}' | xargs)"
  MOUNT_POINT="$(printf '%s\n' "$ATTACH_OUTPUT" | awk -F'\t' '/\/Volumes\// {print $3; exit}')"

  if [[ -z "$MOUNTED_DEVICE" || -z "$MOUNT_POINT" ]]; then
    echo "Error: failed to attach writable DMG ($RW_DMG)" >&2
    exit 1
  fi

  VOL_NAME="$(basename "$MOUNT_POINT")"

  # Hide background asset folder before Finder opens the window
  SETFILE_BIN="$(command -v SetFile || xcrun -f SetFile 2>/dev/null || true)"
  if [[ -n "$SETFILE_BIN" && -d "$MOUNT_POINT/.background" ]]; then
    "$SETFILE_BIN" -a V "$MOUNT_POINT/.background"
  fi

  # Configure Finder installer window layout & background guide
  if [[ -f "$MOUNT_POINT/.background/background.tiff" ]]; then
    osascript <<APPLESCRIPT || echo "Warning: Finder AppleScript skipped; continuing DMG conversion"
tell application "Finder"
  tell disk "$VOL_NAME"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set bounds of container window to {200, 120, 860, 568}
    set viewOptions to the icon view options of container window
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to 116
    set text size of viewOptions to 13
    set background picture of viewOptions to file ".background:background.tiff"
    set position of item "Pomelo.app" of container window to {172, 206}
    set position of item "Applications" of container window to {488, 206}
    update without registering applications
    delay 2
    close
    open
    delay 1
    close
  end tell
end tell
APPLESCRIPT
  fi

  # Install custom mounted volume icon AFTER Finder updates .DS_Store, because Finder's
  # `update without registering applications` clears pre-existing .VolumeIcon.icns & C flag.
  if [[ -f "$VOLUME_ICNS_PATH" ]]; then
    cp "$VOLUME_ICNS_PATH" "$MOUNT_POINT/.VolumeIcon.icns"
  fi
  if [[ -n "$SETFILE_BIN" && -f "$MOUNT_POINT/.VolumeIcon.icns" ]]; then
    "$SETFILE_BIN" -a C "$MOUNT_POINT"
    "$SETFILE_BIN" -a V "$MOUNT_POINT/.VolumeIcon.icns"
  fi
  sync
  if ! hdiutil detach "$MOUNTED_DEVICE" >/dev/null 2>&1; then
    sleep 2
    hdiutil detach "$MOUNTED_DEVICE" -force >/dev/null
  fi
  MOUNTED_DEVICE=""

  hdiutil convert "$RW_DMG" -format ULMO -ov -o "$DMG_PATH" >/dev/null
  rm -f "$RW_DMG"
  RW_DMG=""

  # Apply custom Pomelo volume icon directly to the .dmg file in Finder too
  if [[ -f "$VOLUME_ICNS_PATH" ]]; then
    swift "$SCRIPT_DIR/generate_dmg_assets.swift" --set-file-icon "$VOLUME_ICNS_PATH" "$DMG_PATH" || true
  fi

  (
    cd "$DIST_DIR"
    shasum -a 256 "$DMG_NAME" > SHA256SUMS-macos.txt
  )

  echo "==> DMG installer wizard ready: $DMG_PATH"
  cat "$DIST_DIR/SHA256SUMS-macos.txt"
fi
