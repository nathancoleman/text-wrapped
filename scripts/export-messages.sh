#!/bin/bash
# Saves a consistent copy of your Messages database to iCloud Drive so Text Wrapped can import it.
# Terminal needs Full Disk Access: System Settings → Privacy & Security → Full Disk Access.
set -euo pipefail

SRC="$HOME/Library/Messages/chat.db"
DEST_DIR="${1:-$HOME/Library/Mobile Documents/com~apple~CloudDocs}"
DEST="$DEST_DIR/chat.db"

if ! sqlite3 "$SRC" "SELECT 1" >/dev/null 2>&1; then
  echo "Can't read $SRC. Give your terminal app Full Disk Access and try again." >&2
  exit 1
fi

mkdir -p "$DEST_DIR"
# .backup folds in the write-ahead log, so the copy includes your latest messages.
sqlite3 "$SRC" ".backup '$DEST'"
echo "Saved $(du -h "$DEST" | cut -f1) to $DEST"
echo "On your iPhone: Text Wrapped → Import Messages database → iCloud Drive → chat.db"
echo "Delete it from iCloud Drive once it's imported."
