#!/usr/bin/env bash
set -euo pipefail

CFG="/etc/greetd/config.toml"
LOGIN_USER="${1:-${SUDO_USER:-}}"

if [[ $EUID -ne 0 ]]; then
  echo "请使用 sudo 运行此脚本：sudo $0"
  exit 1
fi
if [[ -z "$LOGIN_USER" || "$LOGIN_USER" == root ]] || ! id "$LOGIN_USER" > /dev/null 2>&1; then
  echo "不知道要自动登录哪个用户，请写在后面：sudo $0 用户名"
  exit 1
fi
if [[ ! -f "$CFG" ]]; then
  echo "找不到 $CFG"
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

echo "✅ 下次开机会自动进入 $LOGIN_USER 的 niri 会话并立即锁屏，Sunshine 随之上线。"
echo "   第一次重启时请在电脑旁确认真的锁上了。"
echo "   自动登录不会解锁 gnome-keyring，用到它的应用可能会再问一次密钥环密码。"
