#!/usr/bin/env bash
# Flash a built firmware onto a nice!nano.
#
# Usage: ./flash.sh [dongle|left|right]   (default: dongle)
#
# Start this while the keyboard still works, then double-press reset on the
# target board. The script asks for the sudo password up front, waits for the
# board's bootloader drive, mounts it and copies zmk.uf2; the board reboots
# itself afterwards.

set -euo pipefail

target="${1:-dongle}"
case "$target" in
  dongle|left|right) ;;
  *) echo "usage: $0 [dongle|left|right]" >&2; exit 1 ;;
esac

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
uf2="$script_dir/../zmk/app/build/$target/zephyr/zmk.uf2"
label="${NICENANO_LABEL:-NICENANO}"
dev="/dev/disk/by-label/$label"

if [ ! -f "$uf2" ]; then
  echo "no firmware at $uf2 - build $target first (see README)" >&2
  exit 1
fi

echo "firmware: $uf2 (built $(date -r "$uf2" '+%Y-%m-%d %H:%M'))"

# Mounting needs root. Ask for the password now, while the keyboard still
# works (the board being flashed can't type once it is in the bootloader),
# and keep the sudo timestamp fresh while we wait.
sudo -v
( while sleep 60; do sudo -n true; done ) 2>/dev/null &
keepalive=$!

mp=""
cleanup() {
  kill "$keepalive" 2>/dev/null || true
  if [ -n "$mp" ]; then
    sudo -n umount "$mp" 2>/dev/null || true
    rmdir "$mp" 2>/dev/null || true
  fi
}
trap cleanup EXIT

echo "waiting for $dev - double-press reset on the $target..."
until [ -e "$dev" ]; do sleep 0.5; done
sleep 1

existing="$(findmnt -n -o TARGET "$dev" || true)"
if [ -n "$existing" ]; then
  dest="$existing"
else
  mp="$(mktemp -d)"
  sudo -n mount -o "uid=$(id -u),gid=$(id -g)" "$dev" "$mp"
  dest="$mp"
fi

echo "copying to $dest"
cp "$uf2" "$dest"/
sync || true
echo "done - $target is rebooting with the new firmware"
