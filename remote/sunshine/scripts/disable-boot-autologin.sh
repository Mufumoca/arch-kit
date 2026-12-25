#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "Run this script with sudo: sudo $0"
  exit 1
fi

python3 - << 'PY'
import re
from pathlib import Path

p = Path("/etc/greetd/config.toml")
text = p.read_text(encoding="utf-8")
p.write_text(re.sub(r"\n?\[initial_session\][\s\S]*?(?=\n\[|\Z)", "", text).rstrip() + "\n", encoding="utf-8")
PY

echo "✅ Autologin is off; the login screen is shown at boot again."
