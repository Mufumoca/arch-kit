#!/usr/bin/env bash
set -euo pipefail

CFG="/etc/greetd/config.toml"
LOGIN_USER="${1:-${SUDO_USER:-}}"

if [[ $EUID -ne 0 ]]; then
  echo "Run this script with sudo: sudo $0"
  exit 1
fi
if [[ -z "$LOGIN_USER" || "$LOGIN_USER" == root ]] || ! id "$LOGIN_USER" > /dev/null 2>&1; then
  echo "Cannot tell which user to log in. Name one: sudo $0 USERNAME"
  exit 1
fi
if [[ ! -f "$CFG" ]]; then
  echo "$CFG not found"
  exit 1
fi

cp -an "$CFG" "${CFG}.bak-sunshine"
LOGIN_USER="$LOGIN_USER" python3 - << 'PY'
import os
import re
from pathlib import Path

p = Path("/etc/greetd/config.toml")
text = p.read_text(encoding="utf-8")
text = re.sub(r"\n?\[initial_session\][\s\S]*?(?=\n\[|\Z)", "", text).rstrip() + "\n"
text += f'\n[initial_session]\ncommand = "/usr/bin/niri-session"\nuser = "{os.environ["LOGIN_USER"]}"\n'
p.write_text(text, encoding="utf-8")
PY

echo "✅ The next boot starts the niri session of $LOGIN_USER, locks it right away and brings Sunshine online."
echo "   Be at the computer for the first reboot and check that it really locks."
echo "   Autologin does not unlock gnome-keyring; apps that use it may ask for the keyring password."
