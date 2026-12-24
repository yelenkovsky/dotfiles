# shellcheck shell=bash
register_package photocraft 395 "PhotoCraft layered image editor (PSD)" install_photocraft

# Latest GitHub release, linux x86_64 AppImage only. Same author and release
# layout as PdfCraft: SHA256SUMS.txt is published next to the assets, and that
# checksum is required.
PHOTOCRAFT_REPO="storytold/photocraft"
PHOTOCRAFT_RELEASES_API="https://api.github.com/repos/$PHOTOCRAFT_REPO/releases/latest"
PHOTOCRAFT_APP_ID="ai.storyteller.photocraft"
PHOTOCRAFT_INSTALL_DIR="/opt/photocraft"
PHOTOCRAFT_APPIMAGE_NAME="PhotoCraft.AppImage"
# Headless CLI shipped inside the AppImage (usr/bin). Running the AppImage
# always starts the GUI, so the CLI is copied out for the Claude Code MCP
# server (`photocraft-cli mcp`).
PHOTOCRAFT_CLI_NAME="photocraft-cli"
PHOTOCRAFT_MCP_NAME="photocraft"
# Without these the MCP server can neither open nor save files; reads anywhere
# in home, writes only in ~/Pictures.
PHOTOCRAFT_MCP_ARGS=(--automation-read-root "$HOME" --automation-write-root "$HOME/Pictures")
PHOTOCRAFT_DOWNLOAD="$STATE_DIR/photocraft-$TIMESTAMP.AppImage"
PHOTOCRAFT_SUMS_FILE="$STATE_DIR/photocraft-$TIMESTAMP.SHA256SUMS.txt"
PHOTOCRAFT_EXTRACT_DIR="$STATE_DIR/photocraft-extract-$TIMESTAMP"
PHOTOCRAFT_DOWNLOAD_URL=""
PHOTOCRAFT_SUMS_URL=""
PHOTOCRAFT_ASSET_NAME=""
# Layered and HDR formats no other installed app claims: PhotoCraft is made the
# default opener for these.
PHOTOCRAFT_DEFAULT_MIME_TYPES=(
  application/x-photocraft image/vnd.adobe.photoshop image/x-psd image/x-psb
  image/openraster application/x-krita image/x-paintnet
  image/x-exr image/vnd.radiance image/qoi
)
# The rest of upstream's MimeType list. Offered under "Open with" only, so
# photos stay with LightCraft and other images with the image viewer.
PHOTOCRAFT_OPEN_WITH_MIME_TYPES=(
  image/png image/jpeg image/tiff image/webp image/gif image/bmp image/x-tga
  image/x-icon image/vnd.microsoft.icon image/x-portable-anymap
  image/x-portable-bitmap image/x-portable-graymap image/x-portable-pixmap
  image/avif
)
register_update_check photocraft "$PHOTOCRAFT_DOWNLOAD"
register_changelog photocraft 'https://github.com/storytold/photocraft/releases/tag/{version}' '/releases/download/([^/]+)/' 'https://github.com/storytold/photocraft/releases'

resolve_photocraft_urls() {
  local json="$STATE_DIR/photocraft-releases-$TIMESTAMP.json"
  local parsed=""
  local name=""
  local url=""
  local count=0

  if command -v gh >/dev/null 2>&1; then
    parsed="$(
      gh api "repos/$PHOTOCRAFT_REPO/releases/latest" \
        --jq '.assets[] | select(.name | test("^photocraft-[0-9][^/]*-linux-x86_64\\.AppImage$")) | "\(.name)\t\(.browser_download_url)"'
    )"
  else
    download_url_to_file "$json" "$PHOTOCRAFT_RELEASES_API"
    if command -v python3 >/dev/null 2>&1; then
      parsed="$(
        python3 - "$json" <<'PY'
import json
import re
import sys

pattern = re.compile(r"^photocraft-[0-9][^/]*-linux-x86_64\.AppImage$")
with open(sys.argv[1], encoding="utf-8") as handle:
    data = json.load(handle)

for asset in data.get("assets", []):
    name = asset.get("name", "")
    if pattern.fullmatch(name):
        print(name + "\t" + asset["browser_download_url"])
PY
      )"
    fi
    rm -f "$json"
  fi

  while IFS=$'\t' read -r name url; do
    [ -n "$name" ] || continue
    PHOTOCRAFT_ASSET_NAME="$name"
    PHOTOCRAFT_DOWNLOAD_URL="$url"
    count=$((count + 1))
  done <<< "$parsed"

  if [ "$count" -ne 1 ]; then
    log "Expected one PhotoCraft linux x86_64 AppImage, found $count"
    return 1
  fi

  case "$PHOTOCRAFT_DOWNLOAD_URL" in
    "https://github.com/$PHOTOCRAFT_REPO/releases/download/"v[0-9]*/photocraft-*-linux-x86_64.AppImage) ;;
    *)
      log "Could not resolve the PhotoCraft x86_64 AppImage from GitHub releases"
      return 1
      ;;
  esac

  PHOTOCRAFT_SUMS_URL="${PHOTOCRAFT_DOWNLOAD_URL%/*}/SHA256SUMS.txt"

  log "PhotoCraft AppImage: $PHOTOCRAFT_DOWNLOAD_URL"
  return 0
}

download_photocraft_appimage() {
  download_url_to_file "$PHOTOCRAFT_DOWNLOAD" "$PHOTOCRAFT_DOWNLOAD_URL" || return 1
  download_url_to_file "$PHOTOCRAFT_SUMS_FILE" "$PHOTOCRAFT_SUMS_URL"
}

verify_photocraft_published_sha256() {
  local expected=""
  local actual=""

  if [ ! -s "$PHOTOCRAFT_DOWNLOAD" ]; then
    log "Downloaded PhotoCraft file is empty: $PHOTOCRAFT_ASSET_NAME"
    return 1
  fi

  if [ "$(stat -c%s "$PHOTOCRAFT_DOWNLOAD")" -lt 10000000 ]; then
    log "Downloaded PhotoCraft file looks too small: $PHOTOCRAFT_ASSET_NAME"
    return 1
  fi

  if [ "$(head -c 4 "$PHOTOCRAFT_DOWNLOAD")" != $'\x7fELF' ]; then
    log "Downloaded PhotoCraft file is not an ELF AppImage: $PHOTOCRAFT_ASSET_NAME"
    return 1
  fi

  if [ "$(head -c 11 "$PHOTOCRAFT_DOWNLOAD" | tail -c 3)" != $'AI\x02' ]; then
    log "Downloaded PhotoCraft file is not an AppImage: $PHOTOCRAFT_ASSET_NAME"
    return 1
  fi

  if [ ! -s "$PHOTOCRAFT_SUMS_FILE" ]; then
    log "Missing published SHA256SUMS.txt for $PHOTOCRAFT_ASSET_NAME"
    return 1
  fi

  expected="$(
    awk -v name="$PHOTOCRAFT_ASSET_NAME" '
      {
        gsub(/\r/, "")
        if ($2 == name) {
          print $1
          exit
        }
      }
    ' "$PHOTOCRAFT_SUMS_FILE"
  )"
  expected="${expected,,}"

  if [[ ! "$expected" =~ ^[0-9a-f]{64}$ ]]; then
    log "Published SHA-256 for $PHOTOCRAFT_ASSET_NAME is missing or not a 64-hex digest"
    return 1
  fi

  actual="$(sha256sum "$PHOTOCRAFT_DOWNLOAD" | awk '{ print $1 }')"
  if [ "$actual" != "$expected" ]; then
    log "SHA-256 mismatch for $PHOTOCRAFT_ASSET_NAME (expected $expected, got $actual)"
    return 1
  fi

  return 0
}

# Only after the checksum passed: pull the hicolor icons out of the AppImage.
extract_photocraft_icons() {
  rm -rf "$PHOTOCRAFT_EXTRACT_DIR"
  mkdir -p "$PHOTOCRAFT_EXTRACT_DIR"
  (
    cd "$PHOTOCRAFT_EXTRACT_DIR" || exit 1
    "$PHOTOCRAFT_DOWNLOAD" --appimage-extract 'usr/share/icons/*' >/dev/null 2>&1 || true
    "$PHOTOCRAFT_DOWNLOAD" --appimage-extract "usr/bin/$PHOTOCRAFT_CLI_NAME" >/dev/null 2>&1 || true
  )
}

install_photocraft_files() {
  local owner="$USER"
  local group
  local icons="$PHOTOCRAFT_EXTRACT_DIR/squashfs-root/usr/share/icons/hicolor"
  local icon rel

  group="$(id -gn "$owner")"

  # Install beside the old file and rename over it, so a running copy never
  # sees a half-written AppImage and a failed copy leaves the old one.
  sudo mkdir -p "$PHOTOCRAFT_INSTALL_DIR" || return 1
  sudo install -m 755 "$PHOTOCRAFT_DOWNLOAD" "$PHOTOCRAFT_INSTALL_DIR/$PHOTOCRAFT_APPIMAGE_NAME.new" || return 1
  sudo mv -f "$PHOTOCRAFT_INSTALL_DIR/$PHOTOCRAFT_APPIMAGE_NAME.new" "$PHOTOCRAFT_INSTALL_DIR/$PHOTOCRAFT_APPIMAGE_NAME" || return 1
  install_appimage_cli "$PHOTOCRAFT_EXTRACT_DIR/squashfs-root/usr/bin/$PHOTOCRAFT_CLI_NAME" "$PHOTOCRAFT_INSTALL_DIR" "$PHOTOCRAFT_CLI_NAME" || return 1
  # User owns the tree so a later in-app replace does not need root.
  sudo chown -R "$owner:$group" "$PHOTOCRAFT_INSTALL_DIR" || return 1
  sudo ln -sfn "$PHOTOCRAFT_INSTALL_DIR/$PHOTOCRAFT_APPIMAGE_NAME" /usr/local/bin/photocraft || return 1

  # Upstream's desktop entry (packaging/linux), with Exec pointed at the
  # installed launcher. AppRun would otherwise write its own copy of this entry
  # to ~/.local/share/applications, which would override this one.
  sudo tee "/usr/share/applications/$PHOTOCRAFT_APP_ID.desktop" >/dev/null <<EOF || return 1
[Desktop Entry]
Type=Application
Name=PhotoCraft
GenericName=Image Editor
Comment=Edit photos and layered PSD documents
Exec=env PHOTOCRAFT_NO_DESKTOP_INTEGRATION=1 /usr/local/bin/photocraft %F
TryExec=/usr/local/bin/photocraft
Icon=$PHOTOCRAFT_APP_ID
Terminal=false
StartupNotify=false
StartupWMClass=$PHOTOCRAFT_APP_ID
Categories=Graphics;2DGraphics;RasterGraphics;Photography;
Keywords=photo;image;editor;psd;layers;retouch;paint;
MimeType=$(printf '%s;' "${PHOTOCRAFT_DEFAULT_MIME_TYPES[@]}" "${PHOTOCRAFT_OPEN_WITH_MIME_TYPES[@]}")
EOF
  sudo chmod 644 "/usr/share/applications/$PHOTOCRAFT_APP_ID.desktop" || return 1

  if [ -d "$icons" ]; then
    while IFS= read -r icon; do
      rel="${icon#"$icons"/}"
      sudo install -D -m 644 "$icon" "/usr/share/icons/hicolor/$rel" || return 1
    done < <(find "$icons" -type f -name "$PHOTOCRAFT_APP_ID.*")
  else
    log "Could not extract PhotoCraft icons; the desktop entry will use the $PHOTOCRAFT_APP_ID icon name"
  fi

  if command -v update-desktop-database >/dev/null 2>&1; then
    sudo update-desktop-database /usr/share/applications || true
  fi
  if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    sudo gtk-update-icon-cache -q /usr/share/icons/hicolor || true
  fi

  set_default_app "$PHOTOCRAFT_APP_ID.desktop" "PhotoCraft" "${PHOTOCRAFT_DEFAULT_MIME_TYPES[@]}"

  rm -rf "$PHOTOCRAFT_EXTRACT_DIR" "$PHOTOCRAFT_DOWNLOAD" "$PHOTOCRAFT_SUMS_FILE"
}

install_photocraft() {
  if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1 && ! command -v gh >/dev/null 2>&1; then
    FAILURES+=("resolve PhotoCraft AppImage (missing required command: curl, wget, or gh)")
    record_status "FAIL" "resolve PhotoCraft AppImage"
    log "Skipping PhotoCraft install because curl, wget, and gh are not installed"
    return 0
  fi

  if ! resolve_photocraft_urls; then
    FAILURES+=("resolve PhotoCraft x86_64 AppImage")
    record_status "FAIL" "resolve PhotoCraft x86_64 AppImage"
    return 0
  fi

  run_step "download PhotoCraft AppImage" download_photocraft_appimage

  if [ ! -e "$PHOTOCRAFT_DOWNLOAD" ]; then
    return 0
  fi

  if ! verify_photocraft_published_sha256; then
    FAILURES+=("verify PhotoCraft checksum")
    record_status "FAIL" "verify PhotoCraft checksum"
    return 0
  fi

  chmod 700 "$PHOTOCRAFT_DOWNLOAD"
  extract_photocraft_icons

  log "Verified PhotoCraft AppImage; installing to $PHOTOCRAFT_INSTALL_DIR"

  # Only the GUI: the whole install dir would also match the photocraft-cli
  # MCP servers Claude Code is running, which survive the CLI rename.
  close_running_app "PhotoCraft" "$PHOTOCRAFT_INSTALL_DIR/$PHOTOCRAFT_APPIMAGE_NAME" || return 0

  run_step "install PhotoCraft AppImage" install_photocraft_files

  if [ -x "$PHOTOCRAFT_INSTALL_DIR/$PHOTOCRAFT_CLI_NAME" ] && command -v claude >/dev/null 2>&1; then
    run_step "register PhotoCraft MCP server in Claude Code" \
      register_claude_mcp "$PHOTOCRAFT_MCP_NAME" "$PHOTOCRAFT_INSTALL_DIR/$PHOTOCRAFT_CLI_NAME" mcp "${PHOTOCRAFT_MCP_ARGS[@]}"
  fi
}
