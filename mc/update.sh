#!/usr/bin/env bash
#
# Link this repo's Midnight Commander skin into place.
#
#   ./mc/update.sh          # link ~/.local/share/mc/skins/synthwave-85.ini
#   ./mc/update.sh --check  # report what would change, change nothing
#
# Only the skin is linked, not ~/.config/mc/ini: mc rewrites that file itself
# whenever a setting is saved, so a symlink to it would have mc editing this
# repo. The skin is selected by MC_SKIN in zshrc instead, which mc reads before
# its ini and which leaves the ini to mc.
#
# ~/.local/share/mc/skins is where mc looks for user skins on macOS as well as
# Linux. Editing mc/synthwave-85.ini here applies on the next start of mc.

set -euo pipefail

DAVCONF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SKIN_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/mc/skins"
BACKUP_SUFFIX="$(date +%Y%m%d%H%M%S).bak"

info() { printf '\033[1;34m==>\033[0m %s\n' "$1"; }
warn() { printf '\033[1;33m==>\033[0m %s\n' "$1"; }

mode=apply
for arg in "$@"; do
  case "$arg" in
    --check) mode=check ;;
    *)       echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

src="$DAVCONF_DIR/mc/synthwave-85.ini"
dest="$SKIN_DIR/synthwave-85.ini"

info "Linking the Midnight Commander skin"

if [ -L "$dest" ] && [ "$(readlink "$dest")" = "$src" ]; then
  printf '    %-24s already linked\n' "synthwave-85.ini"
  exit 0
fi

if [ "$mode" = check ]; then
  if [ -e "$dest" ] || [ -L "$dest" ]; then
    warn "$dest would be backed up and replaced with a link to $src"
  else
    warn "$dest would be linked to $src"
  fi
  exit 0
fi

mkdir -p "$SKIN_DIR"

if [ -e "$dest" ] || [ -L "$dest" ]; then
  warn "backing up $dest -> $dest.$BACKUP_SUFFIX"
  mv "$dest" "$dest.$BACKUP_SUFFIX"
fi

ln -s "$src" "$dest"
printf '    %-24s linked\n' "synthwave-85.ini"
