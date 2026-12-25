#!/usr/bin/env bash
# Usage: sudo enable-virtual-display.sh [OUTPUT], default HDMI-A-1. Pick a connector with nothing plugged in.
set -euo pipefail

OUTPUT="${1:-HDMI-A-1}"
EDID_SRC="$(dirname "$(readlink -f "$0")")/../edid/sunshine-virtual.bin"
EDID_DST="/usr/lib/firmware/edid/sunshine-virtual.bin"

if [[ $EUID -ne 0 ]]; then
  echo "Run this script with sudo: sudo $0"
  exit 1
fi
if [[ ! "$OUTPUT" =~ ^[A-Za-z]+(-[A-Z])?-[0-9]+$ ]]; then
  echo "Bad output name: $OUTPUT (should look like HDMI-A-1)"
  exit 1
fi
for f in "$EDID_SRC" /etc/mkinitcpio.conf /etc/default/grub; do
  if [[ ! -f "$f" ]]; then
    echo "$f not found; nothing was changed. This script only supports mkinitcpio + GRUB."
    exit 1
  fi
done
if ! grep -q '^GRUB_CMDLINE_LINUX_DEFAULT="' /etc/default/grub; then
  echo "/etc/default/grub has no GRUB_CMDLINE_LINUX_DEFAULT=\"...\" line; nothing was changed."
  exit 1
fi

echo "[1/4] Installing the virtual display's EDID ..."
install -Dm644 "$EDID_SRC" "$EDID_DST"

echo "[2/4] Updating /etc/mkinitcpio.conf and /etc/default/grub (originals kept as .bak-sunshine) ..."
cp -an /etc/mkinitcpio.conf /etc/mkinitcpio.conf.bak-sunshine
cp -an /etc/default/grub /etc/default/grub.bak-sunshine
OUTPUT="$OUTPUT" python3 - << 'PY'
import os
import re
from pathlib import Path

output = os.environ["OUTPUT"]
edid = "/usr/lib/firmware/edid/sunshine-virtual.bin"

p = Path("/etc/mkinitcpio.conf")
text = p.read_text(encoding="utf-8")


def add_file(m):
    items = m.group(1).split()
    return f"FILES=({' '.join(items if edid in items else [*items, edid])})"


text, count = re.subn(r"^FILES=\(([^)]*)\)", add_file, text, count=1, flags=re.M)
if count == 0:
    text = text.rstrip() + f"\nFILES=({edid})\n"
p.write_text(text, encoding="utf-8")

p = Path("/etc/default/grub")
text = p.read_text(encoding="utf-8")


def add_args(m):
    drop = (f"drm.edid_firmware={output}:", f"video={output}:")
    tokens = [t for t in m.group(1).split() if not t.startswith(drop)]
    tokens += [f"drm.edid_firmware={output}:edid/sunshine-virtual.bin", f"video={output}:e"]
    return f'GRUB_CMDLINE_LINUX_DEFAULT="{" ".join(tokens)}"'


p.write_text(re.sub(r'^GRUB_CMDLINE_LINUX_DEFAULT="([^"]*)"', add_args, text, count=1, flags=re.M), encoding="utf-8")
PY

echo "[3/4] Rebuilding the initramfs ..."
mkinitcpio -P

echo "[4/4] Regenerating the GRUB config ..."
grub-mkconfig -o /boot/grub/grub.cfg

echo "✅ Virtual display $OUTPUT is set up and works after a reboot. It stays off until a client connects."
