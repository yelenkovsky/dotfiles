# shellcheck shell=bash
register_package util 30 "Utility pacman packages" install_util

# shellcheck disable=SC2034  # passed by name to install_package_group (local -n)
PACMAN_UTIL_PACKAGES=(
  cpupower
  eza
  fuse2
  fzf
  gnupg
  pv
  sshfs
  stow
  tree
  unzip
  viu
  wget
)
# No power-profiles-daemon: Omarchy ships omarchy-power-profiles-daemon, which
# provides and conflicts with it, and pacman -S would offer to remove Omarchy's.

install_util() {
  install_package_group pacman "Utility packages" PACMAN_UTIL_PACKAGES
}
