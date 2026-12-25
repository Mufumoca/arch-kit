#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "Run this script with sudo: sudo $0"
  exit 1
fi

cat > /etc/udev/rules.d/61-sunshine-input-guard.rules << 'RULE'
# Allow active local seat user (uaccess) to exclusively grab physical keyboards/mice
# during Sunshine remote control (RDP-style input isolation), excluding virtual hid devices.
SUBSYSTEM=="input", KERNEL=="event*", ATTRS{phys}=="?*", TAG+="uaccess"
RULE
udevadm control --reload-rules
udevadm trigger --subsystem-match=input

echo "✅ The logged-in user may now grab the local keyboard and mouse, effective immediately. They will be blocked from the next remote session on."
