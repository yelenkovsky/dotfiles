# shellcheck shell=bash
register_package obsidian 175 "Obsidian AppImage" install_obsidian

# Newest GitHub release of obsidianmd/obsidian-releases, x86_64 AppImage only
# (Obsidian-X.Y.Z.AppImage, not the -arm64 one, the tarballs or the .deb).
# Obsidian publishes no checksum file or signature; the SHA-256 is GitHub's
# asset digest, and it is required.
#
# The AppImage goes to /opt/obsidian, owned by the installing user like the
# other AppImages. Vaults and settings (~/.config/obsidian) are never touched.
OBSIDIAN_REPO="obsidianmd/obsidian-releases"
OBSIDIAN_RELEASE_API="https://api.github.com/repos/$OBSIDIAN_REPO/releases/latest"
OBSIDIAN_INSTALL_DIR="/opt/obsidian"
OBSIDIAN_APPIMAGE_NAME="Obsidian.AppImage"
OBSIDIAN_ASSET_PATTERN='^Obsidian-[0-9]+\.[0-9]+\.[0-9]+\.AppImage$'
OBSIDIAN_DOWNLOAD="$STATE_DIR/Obsidian-$TIMESTAMP.AppImage"
OBSIDIAN_ICON_DIR="$STATE_DIR/obsidian-icon-$TIMESTAMP"
OBSIDIAN_DOWNLOAD_URL=""
OBSIDIAN_ASSET_NAME=""
OBSIDIAN_SHA256=""
register_update_check obsidian "$OBSIDIAN_DOWNLOAD"
register_changelog obsidian 'https://obsidian.md/changelog/' '/releases/download/v([^/]+)/' 'https://obsidian.md/changelog/'

resolve_obsidian_url() {
  local json="$STATE_DIR/obsidian-release-$TIMESTAMP.json"
  local parsed=""
  local name=""
  local url=""
  local digest=""
  local count=0

  if command -v gh >/dev/null 2>&1; then
    # gh's --jq takes no --arg, so the regex goes into a jq string literal,
    # where each backslash must be doubled.
    local jq_pattern="${OBSIDIAN_ASSET_PATTERN//\\/\\\\}"
    parsed="$(
      gh api "repos/$OBSIDIAN_REPO/releases/latest" \
        --jq ".assets[] | select(.name | test(\"$jq_pattern\")) | \"\(.name)\t\(.browser_download_url)\t\(.digest // \"\")\""
    )"
  else
    _download_url_to_file "$json" "$OBSIDIAN_RELEASE_API" || return 1
    if command -v python3 >/dev/null 2>&1; then
      parsed="$(
        python3 -I - "$json" "$OBSIDIAN_ASSET_PATTERN" <<'PY'
import json
import re
import sys

pattern = re.compile(sys.argv[2])
with open(sys.argv[1], encoding="utf-8") as handle:
    release = json.load(handle)

for asset in release.get("assets", []):
    name = asset.get("name", "")
    if pattern.fullmatch(name):
        print(name + "\t" + asset["browser_download_url"] + "\t" + (asset.get("digest") or ""))
PY
      )"
    fi
    rm -f "$json"
  fi

  while IFS=$'\t' read -r name url digest; do
    [ -n "$name" ] || continue
    OBSIDIAN_ASSET_NAME="$name"
    OBSIDIAN_DOWNLOAD_URL="$url"
    OBSIDIAN_SHA256="${digest#sha256:}"
    count=$((count + 1))
  done <<< "$parsed"

  if [ "$count" -ne 1 ]; then
    log "Expected one Obsidian x86_64 AppImage in the latest release, found $count"
    return 1
  fi

  case "$OBSIDIAN_DOWNLOAD_URL" in
    "https://github.com/$OBSIDIAN_REPO/releases/download/"v[0-9]*/Obsidian-*.AppImage) ;;
    *)
      log "Could not resolve the Obsidian AppImage from GitHub releases"
      return 1
      ;;
  esac

  OBSIDIAN_SHA256="${OBSIDIAN_SHA256,,}"
  if [[ ! "$OBSIDIAN_SHA256" =~ ^[0-9a-f]{64}$ ]]; then
    log "GitHub gives no SHA-256 digest for $OBSIDIAN_ASSET_NAME; refusing to install it unverified"
    return 1
  fi

  log "Obsidian AppImage: $OBSIDIAN_DOWNLOAD_URL"
  return 0
}

download_obsidian_appimage() {
  download_url_to_file "$OBSIDIAN_DOWNLOAD" "$OBSIDIAN_DOWNLOAD_URL"
}

verify_obsidian_appimage() {
  local actual=""

  if [ ! -s "$OBSIDIAN_DOWNLOAD" ]; then
    log "Downloaded Obsidian file is empty: $OBSIDIAN_ASSET_NAME"
    return 1
  fi

  if [ "$(stat -c%s "$OBSIDIAN_DOWNLOAD")" -lt 10000000 ]; then
    log "Downloaded Obsidian file looks too small: $OBSIDIAN_ASSET_NAME"
    return 1
  fi

  if [ "$(head -c 4 "$OBSIDIAN_DOWNLOAD")" != $'\x7fELF' ]; then
    log "Downloaded Obsidian file is not an ELF AppImage: $OBSIDIAN_ASSET_NAME"
    return 1
  fi

  actual="$(sha256sum "$OBSIDIAN_DOWNLOAD" | awk '{ print $1 }')"
  if [ "$actual" != "$OBSIDIAN_SHA256" ]; then
    log "SHA-256 mismatch for $OBSIDIAN_ASSET_NAME (expected $OBSIDIAN_SHA256, got $actual)"
    return 1
  fi

  return 0
}

# Best effort: the AppImage carries obsidian.png at its root and hicolor icons.
extract_obsidian_icon() {
  local icon=""

  mkdir -p "$OBSIDIAN_ICON_DIR"
  (
    cd "$OBSIDIAN_ICON_DIR" || exit 1
    "$OBSIDIAN_DOWNLOAD" --appimage-extract 'usr/share/icons/hicolor/512x512/apps/*' >/dev/null 2>&1 || true
    "$OBSIDIAN_DOWNLOAD" --appimage-extract '*.png' >/dev/null 2>&1 || true
  )

  icon="$(find "$OBSIDIAN_ICON_DIR" -type f -name '*.png' -printf '%s %p\n' 2>/dev/null | sort -nr | awk 'NR==1 { $1=""; sub(/^ /, ""); print }')"

  if [ -n "$icon" ] && [ -f "$icon" ]; then
    sudo install -D -m 644 "$icon" /usr/share/pixmaps/obsidian.png
    log "Installed Obsidian icon from AppImage: $icon"
    return 0
  fi

  log "Could not extract an Obsidian icon; desktop entry will use the obsidian icon name"
  return 0
}

install_obsidian_files() {
  local owner="$USER"
  local group

  group="$(id -gn "$owner")"

  sudo mkdir -p "$OBSIDIAN_INSTALL_DIR" || return 1
  sudo install -D -m 755 "$OBSIDIAN_DOWNLOAD" "$OBSIDIAN_INSTALL_DIR/$OBSIDIAN_APPIMAGE_NAME" || return 1
  sudo chown -R "$owner:$group" "$OBSIDIAN_INSTALL_DIR" || return 1
  sudo chmod u+rwX "$OBSIDIAN_INSTALL_DIR" "$OBSIDIAN_INSTALL_DIR/$OBSIDIAN_APPIMAGE_NAME" || return 1

  # chrome-sandbox inside a user-owned AppImage cannot be setuid.
  sudo tee /usr/local/bin/obsidian >/dev/null <<EOF || return 1
#!/bin/sh
exec "$OBSIDIAN_INSTALL_DIR/$OBSIDIAN_APPIMAGE_NAME" --no-sandbox "\$@"
EOF
  sudo chmod 755 /usr/local/bin/obsidian || return 1

  sudo tee /usr/share/applications/obsidian.desktop >/dev/null <<EOF || return 1
[Desktop Entry]
Name=Obsidian
Comment=Knowledge base on local Markdown files
Exec=env DESKTOPINTEGRATION=false /usr/local/bin/obsidian %U
TryExec=/usr/local/bin/obsidian
Icon=obsidian
Terminal=false
Type=Application
StartupWMClass=obsidian
MimeType=x-scheme-handler/obsidian;
Categories=Office;
EOF
  sudo chmod 644 /usr/share/applications/obsidian.desktop || return 1
  extract_obsidian_icon

  if command -v update-desktop-database >/dev/null 2>&1; then
    sudo update-desktop-database /usr/share/applications || true
  fi

  rm -rf "$OBSIDIAN_ICON_DIR" "$OBSIDIAN_DOWNLOAD"
}

install_obsidian() {
  if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
    FAILURES+=("download Obsidian AppImage (missing required command: curl or wget)")
    record_status "FAIL" "download Obsidian AppImage"
    log "Skipping Obsidian install because neither curl nor wget is installed"
    return 0
  fi

  if ! resolve_obsidian_url; then
    FAILURES+=("resolve Obsidian x86_64 AppImage")
    record_status "FAIL" "resolve Obsidian x86_64 AppImage"
    return 0
  fi

  run_step "download Obsidian AppImage" download_obsidian_appimage

  if [ ! -e "$OBSIDIAN_DOWNLOAD" ]; then
    return 0
  fi

  if ! verify_obsidian_appimage; then
    FAILURES+=("verify Obsidian checksum")
    record_status "FAIL" "verify Obsidian checksum"
    return 0
  fi

  chmod 700 "$OBSIDIAN_DOWNLOAD"
  log "Verified Obsidian AppImage; installing to $OBSIDIAN_INSTALL_DIR"

  close_running_app --relaunch /usr/local/bin/obsidian "Obsidian" "$OBSIDIAN_INSTALL_DIR" || return 0

  run_step "install Obsidian AppImage" install_obsidian_files
}
