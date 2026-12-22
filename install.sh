#!/bin/sh
# Installs chodak166's yazi fork (nightly binary), the paste-dialog plugin and the
# accompanying yazi configuration. Usage:
#   curl -fsSL https://raw.githubusercontent.com/chodak166/paste-dialog.yazi/main/install.sh | sh
#   curl -fsSL … | sh -s -- --no-deps      # skip installing system packages
set -eu

REPO=https://raw.githubusercontent.com/chodak166/paste-dialog.yazi/main
RELEASE=https://github.com/chodak166/yazi/releases/download/nightly
BIN=$HOME/.local/bin
CONFIG=${YAZI_CONFIG_HOME:-${XDG_CONFIG_HOME:-$HOME/.config}/yazi}
FILES="init.lua keymap.toml yazi.toml theme.toml package.toml"
deps=1
[ "${1-}" = "--no-deps" ] && deps=0

log() { printf '\033[1;32m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mWARNING:\033[0m %s\n' "$*" >&2; }
die() { printf '\033[1;31mERROR:\033[0m %s\n' "$*" >&2; exit 1; }
has() { command -v "$1" >/dev/null 2>&1; }

case "$(uname -m)" in
	x86_64) target=x86_64-unknown-linux-musl ;;
	aarch64) target=aarch64-unknown-linux-musl ;;
	*) die "Unsupported architecture: $(uname -m)" ;;
esac

# git is needed by `ya pkg`, udisks2 (udisksctl) by the mount plugin.
if [ "$deps" = 1 ]; then
	missing=
	has git || missing="$missing git"
	has udisksctl || missing="$missing udisks2"
	if [ -n "$missing" ]; then
		if has sudo && has pacman; then
			sudo pacman -S --needed --noconfirm $missing
		elif has sudo && has apt-get; then
			sudo apt-get update && sudo apt-get install -y $missing
		else
			warn "install these packages manually:$missing"
		fi
	fi
fi
has curl || die "curl is required"
has git || die "git is required by \`ya pkg\`; install it and re-run"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT INT TERM

# Binaries (static musl build: same asset for Arch and Ubuntu)
log "Downloading yazi $target (nightly)"
curl -fsSL "$RELEASE/yazi-$target.zip" -o "$tmp/yazi.zip"
if has unzip; then
	unzip -q "$tmp/yazi.zip" -d "$tmp"
elif tar -xf "$tmp/yazi.zip" -C "$tmp" 2>/dev/null; then
	:   # bsdtar (Arch) reads zip; GNU tar fails and falls through
elif has python3; then
	python3 -m zipfile -e "$tmp/yazi.zip" "$tmp"
else
	die "Cannot extract the archive: need unzip, bsdtar, or python3"
fi
mkdir -p "$BIN"
install -m 755 "$tmp/yazi-$target/yazi" "$tmp/yazi-$target/ya" "$BIN/"

# Configuration: existing files that differ are backed up, then replaced
log "Installing configuration to $CONFIG"
mkdir -p "$CONFIG"
for f in $FILES; do
	curl -fsSL "$REPO/config/$f" -o "$tmp/$f"
	if [ -f "$CONFIG/$f" ] && ! cmp -s "$tmp/$f" "$CONFIG/$f"; then
		backup=${backup:-$CONFIG/backup-$(date +%Y%m%d-%H%M%S)}
		mkdir -p "$backup"
		mv "$CONFIG/$f" "$backup/$f"
		log "Backed up $f to $backup/$f"
	fi
	cp "$tmp/$f" "$CONFIG/$f"
done

# Plugins and flavors pinned in package.toml (--discard: redo any locally modified package)
"$BIN/ya" pkg install --discard

# Report
log "$("$BIN/yazi" --version | sed -n 2p)"
case ":$PATH:" in *":$BIN:"*) ;; *) warn "$BIN is not on your PATH" ;; esac
other=$(command -v yazi || true)
[ "$other" = "$BIN/yazi" ] || warn "yazi resolves to '${other:-nothing}'; put $BIN first on your PATH"
for t in nvim glow eza sqlite3 hexyl; do
	has "$t" || warn "optional tool missing: $t (used by the installed yazi.toml)"
done
log "Done. Start with \`yazi\`; paste conflicts: p, mount: M, open with command: L."
