# shellcheck shell=bash
register_package gaming 50 "Gaming packages" install_gaming

# Steam launch options for any game:
#
#   __NV_PRIME_RENDER_OFFLOAD=1 __VK_LAYER_NV_optimus=NVIDIA_only __GLX_VENDOR_LIBRARY_NAME=nvidia gamemoderun mangohud %command%
#
# The three variables are what prime-run sets, so the game runs on the NVIDIA GPU
# without calling it. MangoJuice only edits MangoHud.conf, so the wrapper is
# mangohud. Do not save in MangoJuice while a game runs: MangoHud reloads the
# file live, and Space Marine 2 crashed inside that reload on 2026-11-07.
#
# Space Marine 2 (app 2183900) uses these instead:
#
#   PROTON_USE_NTSYNC=1 PROTON_ENABLE_WAYLAND=1 __NV_PRIME_RENDER_OFFLOAD=1 __VK_LAYER_NV_optimus=NVIDIA_only __GLX_VENDOR_LIBRARY_NAME=nvidia gamemoderun mangohud %command%
#
# Since patch 14 the game crashes with a null-pointer read in its own exe
# during scene loads (elevators, the battle barge), mostly on Linux kernel 7.2+.
# PROTON_USE_NTSYNC=1 stopped it here (2026-11-12). From patch 15.2 it came
# back (Retail.exe+0x217a7be, read of 0xb); run the game on GE-Proton instead,
# see secure-install/packages/proton-ge.sh. Keep exactly one %command%:
# anything after it is passed to the game as arguments, not run.

# proton-cachyos-slr on the AUR is the baseline x86_64 Steam Linux Runtime build.
# The x86-64-v3 build is a separate GitHub release asset. Steam discovers it
# only from compatibilitytools.d, which is why it does not go under /opt.
# shellcheck disable=SC2034  # passed by name to install_package_group (local -n)
PACMAN_GAMING_PACKAGES=(
  steam
  gamemode
  lib32-gamemode
  mangohud
  lib32-mangohud
  nvidia-prime
)

# shellcheck disable=SC2034  # passed by name to install_package_group (local -n)
AUR_GAMING_PACKAGES=(
  mangojuice
)

# input-remapper turbo fire: hold the MX Master 3S back thumb button (mouse
# button 4, BTN_SIDE) and it clicks the left button every ~30 ms. Left click
# itself stays normal. The preset is per device group; input-remapper names a
# group after its shortest device name ("Logitech MX Master 3S"). Change the
# rate in the GUI (input-remapper-gtk) or in the repo file. The GUI writes
# through the symlink, so its edits land in the repo.
# Anti-cheat games (VAC, EAC, BattlEye) may ban macros; use it offline only.
INPUT_REMAPPER_DEVICE="Logitech MX Master 3S"
INPUT_REMAPPER_PRESET="turbo-fire"
INPUT_REMAPPER_CONFIG_DIR="$HOME/.config/input-remapper-2"

PROTON_CACHYOS_RELEASES_API="https://api.github.com/repos/CachyOS/proton-cachyos/releases?per_page=20"
PROTON_CACHYOS_COMPAT_DIR="$HOME/.local/share/Steam/compatibilitytools.d"
PROTON_CACHYOS_DOWNLOAD="$STATE_DIR/proton-cachyos-slr-v3-$TIMESTAMP.tar.xz"
PROTON_CACHYOS_SHA512_FILE="$STATE_DIR/proton-cachyos-slr-v3-$TIMESTAMP.sha512sum"
PROTON_CACHYOS_DOWNLOAD_URL=""
PROTON_CACHYOS_SHA512=""
PROTON_CACHYOS_TOOL_NAME=""
# No register_update_check: Proton-CachyOS is updated outside this installer,
# so --check does not track it.

cpu_supports_x86_64_v3() {
  local loader="/lib/ld-linux-x86-64.so.2"

  [ -x "$loader" ] || return 1
  "$loader" --help 2>/dev/null | grep -q 'x86-64-v3 (supported'
}

resolve_proton_cachyos_slr_v3() {
  local json="$STATE_DIR/proton-cachyos-releases-$TIMESTAMP.json"
  local parsed=""

  if command -v gh >/dev/null 2>&1; then
    parsed="$(
      gh api "repos/CachyOS/proton-cachyos/releases?per_page=20" \
        --jq '[.[] | .assets[] | select(.name | test("^proton-cachyos-.+-slr-x86_64_v3\\.tar\\.xz$")) | select(.name | contains("sunset") | not)] | .[0].browser_download_url // empty'
    )"
  else
    download_url_to_file "$json" "$PROTON_CACHYOS_RELEASES_API"
    if command -v python3 >/dev/null 2>&1; then
      parsed="$(
        python3 - "$json" <<'PY'
import json
import re
import sys

pattern = re.compile(r"^proton-cachyos-.+-slr-x86_64_v3\.tar\.xz$")

with open(sys.argv[1], encoding="utf-8") as handle:
    releases = json.load(handle)

for release in releases:
    for asset in release.get("assets", []):
        name = asset.get("name", "")
        if "sunset" in name or not pattern.match(name):
            continue
        print(asset.get("browser_download_url", ""))
        raise SystemExit
PY
      )"
    fi
    rm -f "$json"
  fi

  case "$parsed" in
    https://github.com/CachyOS/proton-cachyos/releases/download/*/proton-cachyos-*-slr-x86_64_v3.tar.xz) ;;
    *)
      log "Could not resolve a Proton-CachyOS SLR x86-64-v3 tarball from GitHub releases"
      return 1
      ;;
  esac

  PROTON_CACHYOS_DOWNLOAD_URL="$parsed"
  PROTON_CACHYOS_TOOL_NAME="${parsed##*/}"
  PROTON_CACHYOS_TOOL_NAME="${PROTON_CACHYOS_TOOL_NAME%.tar.xz}"
  log "Proton-CachyOS SLR v3: $PROTON_CACHYOS_DOWNLOAD_URL"
  return 0
}

download_proton_cachyos_slr_v3_checksum() {
  download_url_to_file "$PROTON_CACHYOS_SHA512_FILE" "${PROTON_CACHYOS_DOWNLOAD_URL%.tar.xz}.sha512sum"
}

read_proton_cachyos_slr_v3_checksum() {
  local filename="${PROTON_CACHYOS_TOOL_NAME}.tar.xz"

  PROTON_CACHYOS_SHA512="$(
    awk -v name="$filename" '
      {
        file = $2
        sub(/^\*/, "", file)
        if (file == name) {
          print $1
          exit
        }
      }
    ' "$PROTON_CACHYOS_SHA512_FILE"
  )"

  if [ -z "$PROTON_CACHYOS_SHA512" ]; then
    log "No SHA-512 for $filename in the Proton-CachyOS checksum file"
    return 1
  fi

  return 0
}

download_proton_cachyos_slr_v3_tarball() {
  download_url_to_file "$PROTON_CACHYOS_DOWNLOAD" "$PROTON_CACHYOS_DOWNLOAD_URL"
}

install_proton_cachyos_slr_v3_files() {
  local work="$STATE_DIR/proton-cachyos-slr-v3-extract-$TIMESTAMP"
  local appdir=""
  local dest="$PROTON_CACHYOS_COMPAT_DIR/$PROTON_CACHYOS_TOOL_NAME"

  rm -rf "$work"
  mkdir -p "$work"
  bsdtar -C "$work" -xf "$PROTON_CACHYOS_DOWNLOAD"

  if [ -f "$work/$PROTON_CACHYOS_TOOL_NAME/proton" ]; then
    appdir="$work/$PROTON_CACHYOS_TOOL_NAME"
  else
    appdir="$(find "$work" -type f -name proton -printf '%h\n' | head -1)"
  fi

  if [ -z "$appdir" ] || [ ! -f "$appdir/proton" ] || [ ! -f "$appdir/compatibilitytool.vdf" ]; then
    log "Proton-CachyOS tarball does not contain a proton compatibility tool"
    rm -rf "$work"
    return 1
  fi

  mkdir -p "$PROTON_CACHYOS_COMPAT_DIR"
  rm -rf "$dest"
  cp -a "$appdir" "$dest"
  rm -rf "$work" "$PROTON_CACHYOS_DOWNLOAD" "$PROTON_CACHYOS_SHA512_FILE"
  log "Installed Proton-CachyOS SLR v3 to $dest"
}

remove_baseline_proton_cachyos_slr() {
  local -a command

  if ! pacman -Q proton-cachyos-slr >/dev/null 2>&1; then
    log "Baseline proton-cachyos-slr package is not installed"
    return 0
  fi

  command=(sudo pacman -R)
  [ "$ASSUME_YES" = true ] && command+=(--noconfirm)
  command+=(proton-cachyos-slr)
  "${command[@]}"
}

# gamemoded runs as the user and asks polkit (via pkexec) for its root helpers,
# such as cpugovctl and procsysctl split_lock_mitigate. The gamemode package's
# polkit rule allows them only for members of the gamemode group. Without the
# group those optimisations fail silently. The change takes effect at next login.
add_user_to_gamemode_group() {
  local user="${USER:-$(id -un)}"

  if ! getent group gamemode >/dev/null 2>&1; then
    log "No gamemode group; is the gamemode package installed?"
    return 1
  fi

  if id -nG "$user" | tr ' ' '\n' | grep -qx gamemode; then
    log "$user is already in the gamemode group"
    return 0
  fi

  sudo usermod -aG gamemode "$user"
  log "Added $user to the gamemode group; log out and back in to apply it"
}

install_proton_cachyos_ntsync() {
  if ! modinfo ntsync >/dev/null 2>&1; then
    log "Kernel has no ntsync module; skipping modules-load.d entry"
    return 0
  fi

  printf 'ntsync\n' | sudo tee /etc/modules-load.d/proton-cachyos-slr.conf >/dev/null
}

install_proton_cachyos_slr_v3() {
  local file_size=0
  local actual_hash=""
  local dest=""

  if ! cpu_supports_x86_64_v3; then
    FAILURES+=("install Proton-CachyOS SLR v3 (CPU does not support x86-64-v3)")
    record_status "FAIL" "install Proton-CachyOS SLR v3"
    log "Skipping Proton-CachyOS SLR v3 because this CPU does not support x86-64-v3"
    return 0
  fi

  if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1 && ! command -v gh >/dev/null 2>&1; then
    FAILURES+=("resolve Proton-CachyOS SLR v3 (missing required command: curl, wget, or gh)")
    record_status "FAIL" "resolve Proton-CachyOS SLR v3"
    log "Skipping Proton-CachyOS SLR v3 because curl, wget, and gh are not installed"
    return 0
  fi

  if ! command -v bsdtar >/dev/null 2>&1; then
    FAILURES+=("extract Proton-CachyOS SLR v3 (missing required command: bsdtar)")
    record_status "FAIL" "extract Proton-CachyOS SLR v3"
    log "Skipping Proton-CachyOS SLR v3 because bsdtar is not installed"
    return 0
  fi

  if ! resolve_proton_cachyos_slr_v3; then
    FAILURES+=("resolve Proton-CachyOS SLR x86-64-v3 tarball")
    record_status "FAIL" "resolve Proton-CachyOS SLR x86-64-v3 tarball"
    return 0
  fi

  dest="$PROTON_CACHYOS_COMPAT_DIR/$PROTON_CACHYOS_TOOL_NAME"
  if [ -f "$dest/proton" ] && [ -f "$dest/compatibilitytool.vdf" ]; then
    log "Proton-CachyOS SLR v3 already installed: $dest"
    note_release_already_installed "$PROTON_CACHYOS_DOWNLOAD_URL"
  else
    run_step "download Proton-CachyOS SLR v3 checksum" download_proton_cachyos_slr_v3_checksum

    if [ ! -s "$PROTON_CACHYOS_SHA512_FILE" ]; then
      if [ "$DRY_RUN" != true ]; then
        FAILURES+=("download Proton-CachyOS SLR v3 checksum")
        record_status "FAIL" "download Proton-CachyOS SLR v3 checksum"
      fi
      return 0
    fi

    if ! read_proton_cachyos_slr_v3_checksum; then
      FAILURES+=("parse Proton-CachyOS SLR v3 SHA-512")
      record_status "FAIL" "parse Proton-CachyOS SLR v3 SHA-512"
      return 0
    fi

    run_step "download Proton-CachyOS SLR v3 tarball" download_proton_cachyos_slr_v3_tarball

    if [ ! -e "$PROTON_CACHYOS_DOWNLOAD" ]; then
      return 0
    fi

    if [ ! -s "$PROTON_CACHYOS_DOWNLOAD" ]; then
      FAILURES+=("download Proton-CachyOS SLR v3 tarball (empty file)")
      record_status "FAIL" "download Proton-CachyOS SLR v3 tarball"
      log "Downloaded Proton-CachyOS file is empty: $PROTON_CACHYOS_DOWNLOAD"
      return 0
    fi

    file_size="$(stat -c%s "$PROTON_CACHYOS_DOWNLOAD")"
    if [ "$file_size" -lt 10000000 ]; then
      FAILURES+=("download Proton-CachyOS SLR v3 tarball (file too small: ${file_size} bytes)")
      record_status "FAIL" "download Proton-CachyOS SLR v3 tarball"
      log "Downloaded Proton-CachyOS file looks too small: $PROTON_CACHYOS_DOWNLOAD ($file_size bytes)"
      return 0
    fi

    if [ "$(head -c 6 "$PROTON_CACHYOS_DOWNLOAD")" != $'\xfd7zXZ\x00' ]; then
      FAILURES+=("download Proton-CachyOS SLR v3 tarball (not an xz archive)")
      record_status "FAIL" "download Proton-CachyOS SLR v3 tarball"
      log "Downloaded Proton-CachyOS file is not an xz archive: $PROTON_CACHYOS_DOWNLOAD"
      return 0
    fi

    actual_hash="$(sha512sum "$PROTON_CACHYOS_DOWNLOAD" | awk '{ print $1 }')"
    if [ "$actual_hash" != "$PROTON_CACHYOS_SHA512" ]; then
      FAILURES+=("verify Proton-CachyOS SLR v3 checksum")
      record_status "FAIL" "verify Proton-CachyOS SLR v3 checksum"
      log "Proton-CachyOS SHA-512 mismatch (expected $PROTON_CACHYOS_SHA512, got $actual_hash)"
      rm -f "$PROTON_CACHYOS_DOWNLOAD"
      return 0
    fi

    log "Verified Proton-CachyOS SLR v3 SHA-512 ($file_size bytes)"
    close_running_app "Proton-CachyOS games" "$PROTON_CACHYOS_COMPAT_DIR/$PROTON_CACHYOS_TOOL_NAME" || return 0

    run_step "install Proton-CachyOS SLR v3" install_proton_cachyos_slr_v3_files

    if [ ! -f "$dest/proton" ]; then
      return 0
    fi
  fi

  run_step "remove baseline proton-cachyos-slr package" remove_baseline_proton_cachyos_slr
  run_step "enable ntsync for Proton-CachyOS" install_proton_cachyos_ntsync
}

# Not in AUR_GAMING_PACKAGES: its setup.py installs into whatever python3 is
# first on PATH. With mise's shims first, the package shipped files under
# ~/.local/share/mise/... and pacman refused it as a file conflict (2026-11-22).
# Build with system paths only so it lands in /usr/lib/python3.x. --rebuild
# skips any broken package left in yay's cache from an earlier attempt.
install_input_remapper() {
  local -a command=(yay -S --needed --rebuild)

  if ! command -v yay >/dev/null 2>&1; then
    log "yay is not installed"
    return 1
  fi

  if pacman -Q input-remapper-git >/dev/null 2>&1; then
    log "input-remapper-git is already installed"
    return 0
  fi

  [ "$ASSUME_YES" = true ] && command+=(--noconfirm)
  env PATH="/usr/local/sbin:/usr/local/bin:/usr/bin" "${command[@]}" input-remapper-git
}

enable_input_remapper_service() {
  if ! systemctl list-unit-files input-remapper.service >/dev/null 2>&1; then
    log "No input-remapper.service; is input-remapper-git installed?"
    return 1
  fi

  sudo systemctl enable --now input-remapper.service
}

# The input-remapper-* scripts start with "#!/usr/bin/env python3". In the
# desktop session mise's shims come first on PATH, so that python3 is mise's,
# which cannot import the system-wide inputremapper module: the GUI never
# opens and login autoload fails. User-level copies of the .desktop files take
# precedence over the system ones and call /usr/bin/python3 directly.
# (The root service and the udev rule run with the system PATH and are fine.)
INPUT_REMAPPER_SYSTEM_PYTHON="/usr/bin/python3"

input_remapper_control() {
  "$INPUT_REMAPPER_SYSTEM_PYTHON" /usr/bin/input-remapper-control "$@"
}

install_input_remapper_launchers() {
  local -a pairs=(
    "/usr/share/applications/input-remapper-gtk.desktop:$HOME/.local/share/applications/input-remapper-gtk.desktop"
    "/etc/xdg/autostart/input-remapper-autoload.desktop:$HOME/.config/autostart/input-remapper-autoload.desktop"
    "/etc/xdg/autostart/input-remapper-tray.desktop:$HOME/.config/autostart/input-remapper-tray.desktop"
  )
  local pair source target

  for pair in "${pairs[@]}"; do
    source="${pair%%:*}"
    target="${pair#*:}"
    if [ ! -f "$source" ]; then
      log "Missing $source; is input-remapper-git installed?"
      return 1
    fi
    mkdir -p "$(dirname "$target")"
    sed -E "/^Exec=/s#(^|[ \"=])input-remapper-(gtk|control|tray)#\\1$INPUT_REMAPPER_SYSTEM_PYTHON /usr/bin/input-remapper-\\2#g" \
      "$source" >"$target"
    log "Wrote $target"
  done
}

# Link the preset from the repo and set it to autoload for the device. The
# udev rule shipped with input-remapper runs autoload whenever the receiver is
# plugged in, so this also survives replugging and reboots.
install_input_remapper_turbo_preset() {
  local source="$SCRIPT_DIR/.config/input-remapper-2/presets/$INPUT_REMAPPER_DEVICE/$INPUT_REMAPPER_PRESET.json"
  local preset_dir="$INPUT_REMAPPER_CONFIG_DIR/presets/$INPUT_REMAPPER_DEVICE"
  local target="$preset_dir/$INPUT_REMAPPER_PRESET.json"

  if [ ! -f "$source" ]; then
    log "Missing input-remapper preset in the repo: $source"
    return 1
  fi

  mkdir -p "$preset_dir"
  if [ -e "$target" ] && [ ! -L "$target" ]; then
    mv "$target" "$target.bak-$TIMESTAMP"
    log "Backed up existing preset to $target.bak-$TIMESTAMP"
  fi
  ln -sfn "$source" "$target"

  python3 - "$INPUT_REMAPPER_CONFIG_DIR/config.json" "$INPUT_REMAPPER_DEVICE" "$INPUT_REMAPPER_PRESET" <<'PY'
import json
import os
import sys

path, device, preset = sys.argv[1:4]
config = {}
if os.path.exists(path):
    with open(path, encoding="utf-8") as handle:
        config = json.load(handle)
autoload = config.setdefault("autoload", {})
# Drop this preset from any other device it used to be on.
for other in [d for d, p in autoload.items() if p == preset and d != device]:
    del autoload[other]
autoload[device] = preset
with open(path, "w", encoding="utf-8") as handle:
    json.dump(config, handle, indent=4)
PY

  input_remapper_control --command autoload || log "input-remapper autoload failed; plug the receiver in and rerun"
}

install_gaming() {
  install_package_group pacman "Gaming packages" PACMAN_GAMING_PACKAGES
  install_package_group yay "Gaming AUR packages" AUR_GAMING_PACKAGES
  run_step "add user to gamemode group" add_user_to_gamemode_group
  run_step "install input-remapper" install_input_remapper
  run_step "enable input-remapper service" enable_input_remapper_service
  run_step "install input-remapper launchers" install_input_remapper_launchers
  run_step "install input-remapper turbo-fire preset" install_input_remapper_turbo_preset
  install_proton_cachyos_slr_v3
  # Defined in proton-ge.sh; the proton-ge package still installs or updates
  # it on its own.
  install_proton_ge
}
