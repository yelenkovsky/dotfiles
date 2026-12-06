# shellcheck shell=bash
register_package proton-ge 55 "GE-Proton (Steam compatibility tool)" install_proton_ge

# GE-Proton from GloriousEggroll's GitHub releases, newest x86_64 build.
# Installed by the gaming package too, or alone with ./secure-install.sh proton-ge.
#
# Space Marine 2 (app 2183900) needs it: since build 26074365 (patch 15.2,
# 2026-11-20) the game crashes on Proton-CachyOS and Proton Experimental with
# an access violation reading 0xb at Retail.exe+0x217xxxx on its
# resFILE_LOADER thread. The cause is a stale alert in Wine's
# RtlWaitOnAddress(), fixed in GE-Proton11-12 (GE PR #912); see
# https://github.com/ValveSoftware/Proton/issues/8072. Pick it per game in
# Steam: Properties > Compatibility > GE-Proton11-NN.
#
# Each release is its own tool (compatibilitytool.vdf names it after the tag),
# so new releases are added next to old ones and a game keeps the version it
# was set to until it is switched. Steam finds tools only in
# compatibilitytools.d, which is why this does not go under /opt.

PROTON_GE_LATEST_API="https://api.github.com/repos/GloriousEggroll/proton-ge-custom/releases/latest"
PROTON_GE_COMPAT_DIR="$HOME/.local/share/Steam/compatibilitytools.d"
PROTON_GE_DOWNLOAD="$STATE_DIR/proton-ge-$TIMESTAMP.tar.gz"
PROTON_GE_SHA512_FILE="$STATE_DIR/proton-ge-$TIMESTAMP.sha512sum"
PROTON_GE_DOWNLOAD_URL=""
PROTON_GE_SHA512=""
PROTON_GE_TOOL_NAME=""
register_update_check proton-ge "$PROTON_GE_DOWNLOAD"
register_changelog proton-ge 'https://github.com/GloriousEggroll/proton-ge-custom/releases/tag/{version}' \
  '/download/(GE-Proton[0-9]+-[0-9]+)/' \
  'https://github.com/GloriousEggroll/proton-ge-custom/releases'

resolve_proton_ge() {
  local json="$STATE_DIR/proton-ge-latest-$TIMESTAMP.json"
  local parsed=""

  if command -v gh >/dev/null 2>&1; then
    parsed="$(
      gh api "repos/GloriousEggroll/proton-ge-custom/releases/latest" \
        --jq '[.assets[] | select(.name | test("^GE-Proton[0-9]+-[0-9]+-x86_64\\.tar\\.gz$"))] | .[0].browser_download_url // empty' 2>/dev/null
    )"
  fi

  if [ -z "$parsed" ]; then
    _download_url_to_file "$json" "$PROTON_GE_LATEST_API" || {
      rm -f "$json"
      log "Could not read $PROTON_GE_LATEST_API"
      return 1
    }
    parsed="$(
      python3 -I - "$json" <<'PY'
import json
import re
import sys

pattern = re.compile(r"^GE-Proton[0-9]+-[0-9]+-x86_64\.tar\.gz$")

with open(sys.argv[1], encoding="utf-8") as handle:
    release = json.load(handle)

for asset in release.get("assets", []):
    if pattern.match(asset.get("name", "")):
        print(asset.get("browser_download_url", ""))
        break
PY
    )"
    rm -f "$json"
  fi

  case "$parsed" in
    https://github.com/GloriousEggroll/proton-ge-custom/releases/download/GE-Proton*/GE-Proton*-x86_64.tar.gz) ;;
    *)
      log "Could not resolve a GE-Proton x86_64 tarball from GitHub releases"
      return 1
      ;;
  esac

  PROTON_GE_DOWNLOAD_URL="$parsed"
  PROTON_GE_TOOL_NAME="${parsed##*/}"
  PROTON_GE_TOOL_NAME="${PROTON_GE_TOOL_NAME%-x86_64.tar.gz}"
  log "GE-Proton: $PROTON_GE_DOWNLOAD_URL"
  return 0
}

download_proton_ge_checksum() {
  _download_url_to_file "$PROTON_GE_SHA512_FILE" "${PROTON_GE_DOWNLOAD_URL%.tar.gz}.sha512sum"
}

read_proton_ge_checksum() {
  local filename="${PROTON_GE_DOWNLOAD_URL##*/}"

  PROTON_GE_SHA512="$(
    awk -v name="$filename" '
      {
        file = $2
        sub(/^\*/, "", file)
        if (file == name) {
          print $1
          exit
        }
      }
    ' "$PROTON_GE_SHA512_FILE"
  )"

  case "$PROTON_GE_SHA512" in
    *[!0-9a-f]* | "")
      log "No SHA-512 for $filename in the GE-Proton checksum file"
      PROTON_GE_SHA512=""
      return 1
      ;;
  esac
  [ "${#PROTON_GE_SHA512}" -eq 128 ] || {
    log "Malformed SHA-512 for $filename"
    return 1
  }
}

download_proton_ge_tarball() {
  download_url_to_file "$PROTON_GE_DOWNLOAD" "$PROTON_GE_DOWNLOAD_URL"
}

install_proton_ge_files() {
  local work="$STATE_DIR/proton-ge-extract-$TIMESTAMP"
  local appdir=""
  local dest="$PROTON_GE_COMPAT_DIR/$PROTON_GE_TOOL_NAME"
  local staged="$PROTON_GE_COMPAT_DIR/.$PROTON_GE_TOOL_NAME.new"

  rm -rf "$work"
  mkdir -p "$work"
  bsdtar -C "$work" -xf "$PROTON_GE_DOWNLOAD" || {
    rm -rf "$work"
    return 1
  }

  if [ -f "$work/$PROTON_GE_TOOL_NAME/proton" ]; then
    appdir="$work/$PROTON_GE_TOOL_NAME"
  else
    appdir="$(find "$work" -maxdepth 2 -type f -name proton -printf '%h\n' | head -1)"
  fi

  if [ -z "$appdir" ] || [ ! -f "$appdir/proton" ] || [ ! -f "$appdir/compatibilitytool.vdf" ]; then
    log "GE-Proton tarball does not contain a proton compatibility tool"
    rm -rf "$work"
    return 1
  fi

  # Stage next to the target, then swap, so a failed copy never leaves Steam
  # a half-written tool.
  mkdir -p "$PROTON_GE_COMPAT_DIR"
  rm -rf "$staged"
  cp -a "$appdir" "$staged" || {
    rm -rf "$staged" "$work"
    return 1
  }
  rm -rf "$dest"
  mv "$staged" "$dest"
  rm -rf "$work" "$PROTON_GE_DOWNLOAD" "$PROTON_GE_SHA512_FILE"
  log "Installed $PROTON_GE_TOOL_NAME to $dest; restart Steam to see it"
}

install_proton_ge() {
  local file_size=0
  local actual_hash=""

  # gaming calls this too; in a full run, do it once.
  [ "${PROTON_GE_RAN:-false}" = true ] && return 0
  PROTON_GE_RAN=true

  if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
    FAILURES+=("resolve GE-Proton (missing required command: curl or wget)")
    record_status "FAIL" "resolve GE-Proton"
    return 0
  fi

  if ! command -v bsdtar >/dev/null 2>&1; then
    FAILURES+=("extract GE-Proton tarball (missing required command: bsdtar)")
    record_status "FAIL" "extract GE-Proton tarball"
    return 0
  fi

  if ! command -v gh >/dev/null 2>&1 && ! command -v python3 >/dev/null 2>&1; then
    FAILURES+=("resolve GE-Proton (missing required command: gh or python3)")
    record_status "FAIL" "resolve GE-Proton"
    return 0
  fi

  if ! resolve_proton_ge; then
    FAILURES+=("resolve GE-Proton x86_64 tarball")
    record_status "FAIL" "resolve GE-Proton x86_64 tarball"
    return 0
  fi

  if [ "$CHECK_MODE" != true ] && [ -f "$PROTON_GE_COMPAT_DIR/$PROTON_GE_TOOL_NAME/proton" ]; then
    log "$PROTON_GE_TOOL_NAME is already installed"
    note_release_already_installed "$PROTON_GE_DOWNLOAD_URL"
    record_status "OK" "GE-Proton already current ($PROTON_GE_TOOL_NAME)"
    return 0
  fi

  if [ "$CHECK_MODE" != true ] && [ "$DRY_RUN" != true ]; then
    run_step "download GE-Proton checksum" download_proton_ge_checksum
    if [ ! -s "$PROTON_GE_SHA512_FILE" ] || ! read_proton_ge_checksum; then
      FAILURES+=("read GE-Proton SHA-512")
      record_status "FAIL" "read GE-Proton SHA-512"
      rm -f "$PROTON_GE_SHA512_FILE"
      return 0
    fi
  fi

  run_step "download GE-Proton tarball" download_proton_ge_tarball

  if [ ! -e "$PROTON_GE_DOWNLOAD" ]; then
    return 0
  fi

  file_size="$(stat -c%s "$PROTON_GE_DOWNLOAD")"
  if [ "$file_size" -lt 100000000 ]; then
    FAILURES+=("download GE-Proton tarball (file too small: ${file_size} bytes)")
    record_status "FAIL" "download GE-Proton tarball"
    rm -f "$PROTON_GE_DOWNLOAD" "$PROTON_GE_SHA512_FILE"
    return 0
  fi

  # gzip magic: 1f 8b
  if [ "$(head -c 2 "$PROTON_GE_DOWNLOAD" | od -An -tx1 | tr -d ' \n')" != "1f8b" ]; then
    FAILURES+=("download GE-Proton tarball (not a gzip file)")
    record_status "FAIL" "download GE-Proton tarball"
    rm -f "$PROTON_GE_DOWNLOAD" "$PROTON_GE_SHA512_FILE"
    return 0
  fi

  actual_hash="$(sha512sum "$PROTON_GE_DOWNLOAD" | awk '{ print $1 }')"
  if [ "$actual_hash" != "$PROTON_GE_SHA512" ]; then
    FAILURES+=("verify GE-Proton checksum")
    record_status "FAIL" "verify GE-Proton checksum"
    log "GE-Proton SHA-512 mismatch (expected $PROTON_GE_SHA512, got $actual_hash)"
    rm -f "$PROTON_GE_DOWNLOAD" "$PROTON_GE_SHA512_FILE"
    return 0
  fi

  log "Verified GE-Proton SHA-512; installing to $PROTON_GE_COMPAT_DIR"
  run_step "install GE-Proton" install_proton_ge_files
}
