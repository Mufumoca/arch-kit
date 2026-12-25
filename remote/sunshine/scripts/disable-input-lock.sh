#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "Run this script with sudo: sudo $0"
  exit 1
fi

rm -f /etc/udev/rules.d/61-sunshine-input-guard.rules
udevadm control --reload-rules
udevadm trigger --subsystem-match=input
echo "✅ Removed the udev rule for the local keyboard and mouse."
