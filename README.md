# Dotfiles

Public Fish, Ghostty and Vim setup for a Linux desktop, plus verified installs of desktop apps and a daily check for their updates. Package installs and home-directory symlinks are separate scripts.

```mermaid
flowchart LR
  clone["Clone this repo"]
  link["install.sh<br/>symlink configs"]
  home["$HOME<br/>fish, ghostty, vim, git + signing,<br/>starship, eza, gh, Claude skill"]
  timer["Daily 18:00 UTC timer<br/>(set up by install.sh)"]
  check["secure-install.sh --check<br/>newer release?"]
  notify["Notification<br/>click: changelogs"]
  secure["secure-install.sh<br/>--only app, group, or all"]
  verify["Download + verify<br/>checksum / GPG where published"]
  system["System and user installs<br/>pacman/AUR groups, /opt, /usr/lib,<br/>/usr/local/bin, ~/.local, autostart"]

  clone --> link --> home
  link --> timer --> check --> notify --> secure
  clone --> secure --> verify --> system
  system -. records installed release .-> check
```

## Install

```bash
git clone https://github.com/yelenkovsky/dotfiles.git ~/dotfiles
cd ~/dotfiles
chmod +x install.sh secure-install.sh setup/*.sh
./secure-install.sh --yes   # all packages
./secure-install.sh --list  # named targets (remnote, desktop, aur, …)
./secure-install.sh remnote # one vendor app; groups work the same way
./secure-install.sh audiorelay
./install.sh                # symlink configs into $HOME
```

`install.sh` resolves paths from its own directory, so the clone does not have to live at `~/dotfiles`. It replaces an existing symlink, and moves a real file aside into `~/dotfiles-backup-<timestamp>/`.

`secure-install.sh` loads every `secure-install/packages/*.sh`. Each script registers itself. Package groups (`core`, `desktop`, `util`, `fonts`, `gaming`, `aur`) install through pacman or yay. Gaming also installs `nvidia-prime`, the AUR packages `mangojuice` and `input-remapper-git` (with a turbo-fire preset on the MX Master 3S back button (mouse 4), linked from `.config/input-remapper-2/`), and the Proton-CachyOS Steam Linux Runtime x86-64-v3 build. Vendor apps download an artifact over HTTPS and verify it against the vendor's published checksum or GPG signature. Grayjay, AudioRelay, RemNote, Zotero, Todoist and debtap publish neither, so those get file-type and minimum-size checks only. ZapZap (WhatsApp) publishes no checksums either, so it installs as a per-user Flatpak from Flathub, whose commits flatpak verifies against Flathub's GPG key, and starts from `~/.config/hypr/autostart.lua`. Then they install under `/opt`, `/usr/lib`, `/usr/local/bin` or `~/.local`, with autostart entries where the app needs one. A running app is closed before its files are replaced and reopened afterwards; a new tree is staged and swapped in, so a failed copy keeps the working install. Files that a pacman package still owns are never overwritten: the installer stops and prints the `pacman -Rdd --dbonly` hand-over. `./secure-install.sh --help` shows `--only`, `--skip`, `--dry-run` and `--check`. Logs go to `~/.local/state/dotfiles-installer/`.

## App updates

`./secure-install.sh --check` runs each vendor installer up to the point where it would download the app, compares that release with the one recorded at the last successful install, and lists what is newer, with a link to its release notes. It needs no sudo and installs nothing. `install.sh` sets up a systemd user timer (`setup/update-check-timer.sh`) that runs the check daily at 18:00 UTC and sends a notification; clicking it opens the changelogs. Update with the command the check prints, for example `./secure-install.sh --only slack zoom`. Apps that update themselves (RemNote) are not checked.

## What is linked

| Path | Role |
| --- | --- |
| `.vimrc` | Vim |
| `.gitconfig` | Git identity, `gh` credential helper, and SSH commit signing through the Proton Pass SSH agent |
| `.config/git/allowed_signers` | Public signing key, so `git log --show-signature` verifies commits locally |
| `.config/fish`, `.config/omf` | Fish + Oh My Fish |
| `.config/starship.toml` | Prompt |
| `.config/ghostty` | Terminal |
| `.config/eza` | `ls` replacement theme |
| `.config/gh/config.yml` | GitHub CLI settings. Account credentials stay in a local `hosts.yml` |
| `.claude/skills/add-secure-install-app` | Claude Code skill for adding apps to `secure-install/packages/`, linked at `~/.claude/skills/add-secure-install-app` |

The Omarchy theme hooks (`.config/omarchy`) stay in the clone. Link that path yourself when you want it in `$HOME`.

## Extra setup

Run these by hand when you need them.

- `setup/update-check-timer.sh` — the daily update-check timer (`install.sh` runs it; `--remove` turns it off)
- `setup/kokoro-reader.sh` — `read-aloud`: select text, press a hotkey, and [Kokoro](https://huggingface.co/hexgrad/Kokoro-82M) reads it aloud offline (`kokoro-reader/`). Bind `read-aloud toggle` to a key; press it again to stop. In apps that never set the primary selection (PdfCraft, many Electron apps), press Ctrl+C before the key: it reads whichever of the clipboard and the selection changed last. `read-aloud pause|prev|next|slower|faster|voice` step through sentences and set speed and voice (saved in `~/.config/kokoro-reader/settings.json`); while reading it is an MPRIS player, so media keys and the Omarchy Media widget work too. On Omarchy it also installs the `xbloc.read-along` shell panel, which shows the sentence with the spoken word highlighted (`read-aloud panel` turns it on/off). `read-aloud shadow` pauses after each sentence so you can repeat it aloud, and a text read before resumes where it stopped (`read-aloud restart` goes back to the top). `read-aloud keys` shows a menu of the shortcuts (picking one runs it). Copied pages lose their page numbers and running headers; a selection of a word or two is said slowly, twice; `read-aloud queue` adds the selection after what is playing; `read-aloud save` keeps the current sentence in `~/.local/share/kokoro-reader/saved-sentences.md` (`saved` opens it); `read-aloud pronounce <word> <respelling>` fixes a word Kokoro says wrong (`~/.config/kokoro-reader/pronunciations.tsv`). Polish text is detected and read by [Piper](https://github.com/OHF-Voice/piper1-gpl) Polish voices (Kokoro has none), chosen separately in the voice menu. `--cpu` skips the ~5 GB CUDA download, `--remove` uninstalls
- `setup/pass-autotype.sh` — `pass-autotype`: pick a Proton Pass login from an Omarchy menu and type it into the focused window with `wtype` (Proton Pass's own autotype needs the RemoteDesktop portal, which Hyprland lacks). Choose username, Tab, password (optionally Enter), or either field alone. Login titles (no secrets) are saved in `$XDG_RUNTIME_DIR` so the menu opens at once and refresh in the background after 15 minutes; `pass-autotype --refresh` refreshes now. `VAULTS=(...)` at the top of the script picks the vaults. Needs `pass-cli login` once; bind `pass-autotype` to a key. `--remove` uninstalls
- `setup/setup-wireshark.sh` — capture group permissions. Install Wireshark separately
- `setup/usb.sh` — format a removable drive as one FAT32 partition and mount it at `/mnt/usb`
- `setup/usb-remount.sh` — remount that drive with user write permissions

## Updating

These files are the copies that `$HOME` should symlink to. Edit them here (or via the home symlink), then commit in this repository.

## License

[MIT](LICENSE)
