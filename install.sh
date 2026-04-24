#!/usr/bin/env bash
#
# Symlink sed-dispatch into /usr/local/bin. Idempotent.

set -eu

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TARGET_DIR="/usr/local/bin"

if [ ! -d "$TARGET_DIR" ]; then
    echo "Creating $TARGET_DIR (requires sudo)..."
    sudo mkdir -p "$TARGET_DIR"
fi

if [ -w "$TARGET_DIR" ]; then
    ln -sf "$SCRIPT_DIR/sed-dispatch" "$TARGET_DIR/sed-dispatch"
else
    sudo ln -sf "$SCRIPT_DIR/sed-dispatch" "$TARGET_DIR/sed-dispatch"
fi

echo "Installed: $TARGET_DIR/sed-dispatch → $SCRIPT_DIR/sed-dispatch"
echo
echo "Add to ~/.zshrc:"
echo "  alias grep='rg'"
echo "  alias find='bfs'"
echo "  alias sed='$TARGET_DIR/sed-dispatch'"
