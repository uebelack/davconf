#!/usr/bin/env bash
#
# Bring this machine up to date with the config in this repo.
#
#   ./update.sh                 # packages + zsh + the editor, then — on a Mac —
#                               #   the terminal, window manager and themes and
#                               #   the macOS system tweaks
#   ./update.sh dev cloud       # …with the named brew profiles instead of
#                               #   the ones in ~/.config/davconf/profiles
#                               #   (macOS only; apt/Packages has no profiles)
#   ./update.sh --no-pull       # skip the git pull (escape hatch, see below)
#
# Safe to run any time: every step is idempotent, so the first run on a new
# machine installs everything and later runs only apply what has changed.
# zsh/autoupdate.zsh runs this once a day in the background.
#
# Two kinds of machine run this. The Macs get everything. The Ubuntu box is
# headless and reached only over ssh, so it gets the modules that make sense
# without a screen — packages, zsh, Neovim — and nothing else is even
# attempted. See the module section at the bottom for which is which.
#
# The git pull always runs. Config committed on another machine only reaches
# this one through it, so a quietly skipped pull leaves the machine silently
# stale — which is the one failure this script exists to prevent. It is
# --ff-only, and that is what makes running it unconditionally safe: git
# refuses rather than rewriting history or overwriting a modified file. When
# the pull cannot happen, the run continues with the checked-out version and
# says so loudly, with git's own reason. --no-pull is the deliberate opt-out.

set -euo pipefail
DAVCONF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OS="$(uname -s)"

info() { printf '\033[1;34m==>\033[0m %s\n' "$1"; }
warn() { printf '\033[1;33m==>\033[0m %s\n' "$1"; }

args=()
pull=yes
for arg in "$@"; do
  case "$arg" in
    --no-pull) pull=no ;;
    *)         args+=("$arg") ;;
  esac
done

# --- pick up config committed on another machine -----------------------------
# This runs on every invocation. A dirty working tree is no longer a reason to
# skip it: --ff-only never rewrites history, and git aborts the pull by itself
# if an incoming change would overwrite a locally modified file. Guarding
# against that up front only meant a machine with one stray edit stopped
# receiving config updates entirely, without anyone noticing.
#
# Failure is never fatal — offline, no remote, diverged history — but it is
# always reported, with git's own message, so a machine that has stopped
# updating is visible in the log rather than looking like a clean run.
if [ "$pull" = no ]; then
  warn "Skipping the git pull (--no-pull) — this run may apply stale config."
elif [ "${DAVCONF_PULLED:-0}" = 1 ]; then
  : # already pulled by the run that re-executed us, see below
elif [ ! -d "$DAVCONF_DIR/.git" ]; then
  warn "$DAVCONF_DIR is not a git checkout — cannot pull, using it as it is."
else
  info "Pulling the latest config"
  before="$(git -C "$DAVCONF_DIR" rev-parse HEAD)"

  if pull_out="$(git -C "$DAVCONF_DIR" pull --ff-only 2>&1)"; then
    after="$(git -C "$DAVCONF_DIR" rev-parse HEAD)"
    if [ "$before" = "$after" ]; then
      info "Already current ($(git -C "$DAVCONF_DIR" log -1 --format='%h %s'))"
    else
      info "Updated to $(git -C "$DAVCONF_DIR" log -1 --format='%h %s')"

      # The pull just rewrote this file underneath a running bash, which reads
      # a script incrementally and would carry on at a now-meaningless byte
      # offset. Start over from the new version — nothing has run yet, so this
      # repeats no work. It cannot loop: the second run's pull finds nothing
      # new, and DAVCONF_PULLED skips its network round-trip anyway.
      info "Restarting with the updated update.sh"
      export DAVCONF_PULLED=1
      exec "$DAVCONF_DIR/update.sh" ${@+"$@"}
    fi
  else
    warn "git pull failed — continuing with the checked-out version:"
    printf '%s\n' "$pull_out" | sed 's/^/    /'
  fi
fi

# --- modules -----------------------------------------------------------------
# Every module runs, even when an earlier one failed. A third-party brew tap
# breaking upstream is not a reason for this machine's shell, terminal, browser
# and macOS settings to stop being updated — the same reasoning the git pull
# above already uses. Failures are collected, named at the end, and still make
# the whole run exit non-zero, so nothing is quietly swallowed.
failed=" "
run_module() {
  local name="$1"
  shift
  # The `if` is what suspends `set -e` for the call: without it the first
  # failing module would still take the whole script down.
  if "$DAVCONF_DIR/$name/update.sh" ${@+"$@"}; then
    return 0
  fi
  warn "$name/update.sh failed — continuing with the rest."
  failed="$failed$name "
}

# Packages first: every module below configures something these install.
#
# Which package manager is a fact about the machine rather than a choice, so
# this is a branch and not a flag. brew/update.sh installs Homebrew itself if
# the Mac does not have it yet; apt/update.sh takes apt as given, which on
# Ubuntu it is. Both accept the same flags — --check, --upgrade — which is what
# lets the daily auto-update pass one command line to either of them.
if [ "$OS" = Darwin ]; then
  run_module brew ${args+"${args[@]}"}
else
  run_module apt ${args+"${args[@]}"}
fi

# brew/update.sh runs in its own process, so a Homebrew it just installed is
# not on our $PATH. Load it here too, or zsh/update.sh would not find brew.
if ! command -v brew >/dev/null; then
  for prefix in /opt/homebrew /usr/local; do
    [ -x "$prefix/bin/brew" ] && eval "$("$prefix/bin/brew" shellenv)" && break
  done
fi

# Straight after the packages: a JDK a Brewfile or apt/Packages just installed
# is registered with jenv in the same run, rather than sitting on disk unusable
# until noticed.
run_module jenv

run_module zsh

# The editor. Links the config and installs any plugin lazy.nvim is missing; it
# never updates the ones already there, so an unattended daily run cannot move
# them underneath a working machine.
run_module nvim

# The palette every theme in this repo is a copy of. Configures nothing — it
# reports the copies that have drifted away from palette/synthwave-85.json.
# Above the macOS line because the two themes it checks, Ghostty's config and
# the Neovim colour scheme, are both on the headless box too.
run_module palette

# The Midnight Commander skin, in the same palette. Above the macOS line with
# the other terminal programs: mc is installed on the headless box too.
run_module mc

# --- macOS only --------------------------------------------------------------
# Everything from here needs a screen in front of the machine. A terminal
# emulator, a window manager, a keyboard remapper and four editor colour
# schemes are all nothing at all on a box reached over ssh — so on anything
# that is not a Mac the run ends here rather than symlinking configs no
# process on that machine will ever read.
#
# mac/update.sh checks `uname` for itself as well; the others do not, and this
# is the single place that decides it for all of them.
if [ "$OS" != Darwin ]; then
  if [ "$failed" != " " ]; then
    warn "Finished with failures in:$failed"
    exit 1
  fi
  info "Not macOS — the terminal, window manager, theme and system modules do not apply."
  exit 0
fi

# Terminal configuration. Just a symlink, so it is cheap and cannot fail in a
# way that matters — but it goes after zsh, since the two are read together the
# next time a terminal opens.
run_module ghostty

# Window management is opt-in: only a machine with the `wm` brew profile gets
# AeroSpace and Karabiner installed, so only that machine gets them configured.
# The selection is worked out the same way brew/update.sh does it — profiles
# named on the command line win over the machine's file, --all wins over both.
wm_selected() {
  local arg named=no
  for arg in ${args+"${args[@]}"}; do
    case "$arg" in
      --all) return 0 ;;
      -*)    ;;
      wm)    return 0 ;;
      *)     named=yes ;;
    esac
  done
  [ "$named" = yes ] && return 1
  local file="${XDG_CONFIG_HOME:-$HOME/.config}/davconf/profiles"
  [ -f "$file" ] && sed -E 's/#.*//; s/[[:space:]]+//g' "$file" | grep -qx wm
}

if wm_selected; then
  # The leader key AeroSpace itself cannot provide: fn is not one of its four
  # modifiers and never reaches it, so Karabiner turns caps lock into
  # cmd+ctrl+alt below the level any hotkey sees. Runs before aerospace because
  # the rule is generated from that module's bindings.
  run_module karabiner

  # Window management. Just a symlink like the terminal config, but this one can
  # tell a running AeroSpace to re-read it, so it applies without a restart.
  run_module aerospace
else
  info "No wm profile — skipping AeroSpace and Karabiner."
fi

# The browser, next to the terminal it shares a palette with. Builds the theme
# and reports it; loading it is a one-off manual step Chrome allows no way
# around, and the module goes quiet once a machine opts out or has it applied.
run_module chrome

# The GUI editors, same palette again. Links the theme extension into VS Code and
# Cursor; picking it is a one-off per editor, in a settings.json this repo does
# not own.
run_module vscode

# The JetBrains IDEs, same palette again. Builds the theme plugin — no Gradle,
# no JDK, it is three files in a jar — and installs it into every IDE found.
run_module intellij

# macOS system defaults. No-op on anything else, and a no-op here too unless a
# setting has actually drifted — it restarts only the apps whose settings changed.
run_module mac

if [ "$failed" != " " ]; then
  warn "Finished with failures in:$failed"
  exit 1
fi
