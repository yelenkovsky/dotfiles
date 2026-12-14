#!/usr/bin/env bash
# Install pass-autotype: pick a Proton Pass login from a menu and type it into
# the focused window. Proton Pass's own autotype needs the RemoteDesktop portal,
# which Hyprland's portal does not provide; this uses pass-cli and wtype instead.
#
#   ~/.local/bin/pass-autotype   the command (symlink to pass-autotype/pass-autotype)
#
# Keybindings are machine-specific and live in dotfiles-private; bind
# `pass-autotype` to a key. Sign in once with `pass-cli login`. Which vaults
# are offered is set by VAULTS=(...) at the top of the script.
#
# Usage: setup/pass-autotype.sh [--remove]

set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$DOTFILES_DIR/pass-autotype/pass-autotype"
BIN="$HOME/.local/bin/pass-autotype"

if [ "${1-}" = "--remove" ]; then
  rm -f "$BIN"
  rm -rf "${XDG_RUNTIME_DIR:-/tmp/pass-autotype-$UID}/pass-autotype"
  echo "Removed $BIN and its saved login list"
  exit 0
fi

missing=0
for cmd in pass-cli wtype jq notify-send omarchy-menu-select flock setsid; do
  command -v "$cmd" >/dev/null || { echo "Missing $cmd" >&2; missing=1; }
done
(( missing )) && exit 1

mkdir -p "$(dirname "$BIN")"
if [ -e "$BIN" ] && [ ! -L "$BIN" ]; then
  mv "$BIN" "$BIN.bak.$(date +%s)"
  echo "Moved the existing $BIN aside"
fi
ln -sfn "$SRC" "$BIN"
echo "Linked $BIN -> $SRC"
