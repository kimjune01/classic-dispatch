#!/usr/bin/env bash
#
# Symlink sed-dispatch into a user-writable bin dir.
# Override with PREFIX=/path/to/bin ./install.sh
#
# Preflights required dependencies.

set -eu

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TARGET_DIR="${PREFIX:-$HOME/.local/bin}"

# Preflight: check required binaries.
missing=()
for cmd in bfs rg sd; do
    command -v "$cmd" >/dev/null 2>&1 || missing+=("$cmd")
done
if [ ${#missing[@]} -gt 0 ]; then
    echo "Missing required tools: ${missing[*]}"
    echo "Install them first, e.g.:  brew install ${missing[*]}"
    exit 1
fi

mkdir -p "$TARGET_DIR"

if [ ! -w "$TARGET_DIR" ]; then
    echo "Target dir not writable: $TARGET_DIR"
    echo "Re-run with a writable PREFIX, e.g.:  PREFIX=/usr/local/bin sudo ./install.sh"
    exit 1
fi

ln -sf "$SCRIPT_DIR/sed-dispatch" "$TARGET_DIR/sed-dispatch"

echo "Installed: $TARGET_DIR/sed-dispatch -> $SCRIPT_DIR/sed-dispatch"
echo
echo "Ensure $TARGET_DIR is on your PATH, then add to ~/.zshrc:"
echo "  alias grep='rg'"
echo "  alias find='bfs'"
echo "  alias sed='$TARGET_DIR/sed-dispatch'"
