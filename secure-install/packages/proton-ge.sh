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
# so a game keeps the version it was set to until it is switched. After the
# newest is in place, older GE-Proton versions (about 1.6 GB each) are removed,
# except ones a game is still set to in Steam's config.vdf: deleting those
# would leave the game unable to start. Switch the game to the new version and
# the next run removes the old one. Steam finds tools only in
# compatibilitytools.d, which is why this does not go under /opt.
#
# The newest version is also made the default for all games (Steam Play's tool
# for all titles), and games set to an older GE-Proton are moved to it; games
# set to another tool keep it. Steam is closed for that edit and reopened,
# unless a game is running.
#
# GE publishes only x86_64 (baseline) and aarch64 builds, no x86-64-v3 build
# like Proton-CachyOS.

PROTON_GE_LATEST_API="https://api.github.com/repos/GloriousEggroll/proton-ge-custom/releases/latest"
PROTON_GE_COMPAT_DIR="$HOME/.local/share/Steam/compatibilitytools.d"
PROTON_GE_STEAM_CONFIG="$HOME/.local/share/Steam/config/config.vdf"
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

# Print the compatibility tool names games are set to, one per line, from the
# CompatToolMapping block of Steam's config.vdf.
steam_compat_tools_in_use() {
  awk '
    /"CompatToolMapping"/ { inside = 1; depth = 0; next }
    inside && /\{/ { depth++ }
    inside && /\}/ { depth--; if (depth == 0) exit }
    inside && $1 == "\"name\"" { gsub(/"/, "", $2); print $2 }
  ' "$PROTON_GE_STEAM_CONFIG"
}

# The internal name Steam stores for a tool directory (e.g. GE-Proton11-17-x86_64).
proton_ge_internal_name() {
  awk '/"compat_tools"/ { found = 1; next }
    found && /^[[:space:]]*"/ { gsub(/^[[:space:]]*"|".*$/, ""); print; exit }
  ' "$1/compatibilitytool.vdf" 2>/dev/null
}

# Rewrite config.vdf (stdin to stdout) so the newest GE-Proton is the default
# for every game: the "0" entry of CompatToolMapping (Steam Play's tool for all
# titles; added if missing) and every game set to an older GE-Proton point to
# NEW. Games set on purpose to another tool (e.g. Proton-CachyOS) keep it.
rewrite_steam_compat_mapping() {
  awk -v new="$1" '
    function set_value(line) {
      sub(/"[^"]*"[[:space:]]*$/, "\"" new "\"", line)
      return line
    }
    !inside && /^[[:space:]]*"CompatToolMapping"[[:space:]]*$/ { inside = 1; depth = 0; print; next }
    inside {
      if ($0 ~ /^[[:space:]]*\{[[:space:]]*$/) { depth++; print; next }
      if ($0 ~ /^[[:space:]]*\}[[:space:]]*$/) {
        depth--
        if (depth == 0) {
          if (!seen_default) {
            indent = $0; sub(/\}.*/, "", indent)
            print indent "\t\"0\""
            print indent "\t{"
            print indent "\t\t\"name\"\t\t\"" new "\""
            print indent "\t\t\"config\"\t\t\"\""
            print indent "\t\t\"priority\"\t\t\"75\""
            print indent "\t}"
          }
          inside = 0
        }
        print; next
      }
      if (depth == 1 && $0 ~ /^[[:space:]]*"[^"]*"[[:space:]]*$/) {
        key = $0; gsub(/[[:space:]"]/, "", key)
        if (key == "0") seen_default = 1
        print; next
      }
      if (depth == 2 && $1 == "\"name\"") {
        value = $2; gsub(/"/, "", value)
        if (key == "0" || value ~ /^GE-Proton[0-9]+-[0-9]+-x86_64$/) { print set_value($0); next }
      }
    }
    { print }
  '
}

steam_is_running() {
  pgrep -u "$(id -u)" -x steam >/dev/null 2>&1
}

# Make the newest GE-Proton the default for all games. Steam writes
# config.vdf when it exits, so an edit made while it runs is lost: close it
# cleanly first (and reopen it afterwards), but never while a game is running.
set_proton_ge_default() {
  local internal=""
  local tmp="$PROTON_GE_STEAM_CONFIG.proton-ge.tmp"
  local waited=0

  internal="$(proton_ge_internal_name "$PROTON_GE_COMPAT_DIR/$PROTON_GE_TOOL_NAME")"
  if [ -z "$internal" ]; then
    log "Could not read the tool name of $PROTON_GE_TOOL_NAME"
    return 1
  fi

  if [ ! -r "$PROTON_GE_STEAM_CONFIG" ]; then
    log "No $PROTON_GE_STEAM_CONFIG yet (start Steam once); GE-Proton is not the default"
    return 0
  fi

  rewrite_steam_compat_mapping "$internal" <"$PROTON_GE_STEAM_CONFIG" >"$tmp" || {
    rm -f "$tmp"
    return 1
  }
  if cmp -s "$tmp" "$PROTON_GE_STEAM_CONFIG"; then
    rm -f "$tmp"
    log "$internal is already the default for all games"
    return 0
  fi
  rm -f "$tmp"

  if steam_is_running; then
    if pgrep -u "$(id -u)" -x reaper >/dev/null 2>&1; then
      log "A game is running; not closing Steam. Rerun ./secure-install.sh proton-ge after it to make $internal the default"
      return 0
    fi
    log "Closing Steam to change its default compatibility tool"
    steam -shutdown >/dev/null 2>&1 &
    while steam_is_running && [ "$waited" -lt 60 ]; do
      sleep 1
      waited=$((waited + 1))
    done
    if steam_is_running; then
      log "Steam did not exit within 60s; GE-Proton is not the default"
      return 1
    fi
    REOPEN_LABELS+=("Steam")
    REOPEN_COMMANDS+=("steam")
  fi

  # Re-read after Steam exited: it may have written the file on the way out.
  rewrite_steam_compat_mapping "$internal" <"$PROTON_GE_STEAM_CONFIG" >"$tmp" || {
    rm -f "$tmp"
    return 1
  }
  [ -s "$tmp" ] || {
    rm -f "$tmp"
    return 1
  }
  cp -p "$PROTON_GE_STEAM_CONFIG" "$PROTON_GE_STEAM_CONFIG.before-proton-ge" || return 1
  mv "$tmp" "$PROTON_GE_STEAM_CONFIG" || return 1
  log "$internal is now the default for all games (backup: config.vdf.before-proton-ge)"
}

remove_old_proton_ge() {
  local in_use=""
  local dir=""
  local name=""
  local internal=""

  [ -n "$PROTON_GE_TOOL_NAME" ] && [ -f "$PROTON_GE_COMPAT_DIR/$PROTON_GE_TOOL_NAME/proton" ] || {
    log "Newest GE-Proton is not installed; keeping older versions"
    return 0
  }

  # Without Steam's config there is no way to tell which versions games use.
  if [ ! -r "$PROTON_GE_STEAM_CONFIG" ]; then
    log "Cannot read $PROTON_GE_STEAM_CONFIG; keeping older GE-Proton versions"
    return 0
  fi
  in_use="$(steam_compat_tools_in_use)"

  for dir in "$PROTON_GE_COMPAT_DIR"/GE-Proton*; do
    [ -d "$dir" ] || continue
    name="${dir##*/}"
    [[ "$name" =~ ^GE-Proton[0-9]+-[0-9]+$ ]] || continue
    [ "$name" != "$PROTON_GE_TOOL_NAME" ] || continue
    # Only versions older than the newest; leave anything newer alone.
    [ "$(printf '%s\n%s\n' "$name" "$PROTON_GE_TOOL_NAME" | sort -V | head -1)" = "$name" ] || continue

    internal="$(proton_ge_internal_name "$dir")"
    if [ -n "$internal" ] && grep -qxF "$internal" <<<"$in_use"; then
      log "Keeping $name: a game is still set to it in Steam (switch it to $PROTON_GE_TOOL_NAME)"
      continue
    fi

    rm -rf -- "${PROTON_GE_COMPAT_DIR:?}/$name" || return 1
    log "Removed old $name"
  done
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
    run_step "make GE-Proton the default for all games" set_proton_ge_default
    run_step "remove old GE-Proton versions" remove_old_proton_ge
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
  run_step "make GE-Proton the default for all games" set_proton_ge_default
  run_step "remove old GE-Proton versions" remove_old_proton_ge
}
