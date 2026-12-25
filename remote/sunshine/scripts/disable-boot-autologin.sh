#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "请使用 sudo 运行此脚本：sudo $0"
  exit 1
fi

python3 - << 'PY'
import re
from pathlib import Path

p = Path("/etc/greetd/config.toml")
text = p.read_text(encoding="utf-8")
p.write_text(re.sub(r"\n?\[initial_session\][\s\S]*?(?=\n\[|\Z)", "", text).rstrip() + "\n", encoding="utf-8")
PY

echo "✅ 已关闭开机自动登录，恢复为开机显示登录界面。"
