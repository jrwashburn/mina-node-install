#!/bin/bash
# Installs this checkout's download-missing-blocks.sh on the node and restarts its service if it is running.
set -euo pipefail
cd "$(dirname "$0")"

SOURCE=scripts/download-missing-blocks.sh
TARGET=/usr/local/bin/download-missing-blocks.sh
SERVICE=mina-missing-blocks.service

bash -n "$SOURCE"

if cmp -s "$SOURCE" "$TARGET"; then
  echo "$TARGET is already up to date"
  exit 0
fi

sudo install -b -m 755 "$SOURCE" "$TARGET"
echo "Updated $TARGET (a replaced version is kept as $TARGET~)"

if systemctl --user is-active --quiet "$SERVICE"; then
  systemctl --user restart "$SERVICE"
  echo "Restarted $SERVICE"
else
  echo "$SERVICE is not running, so it was not restarted"
fi
