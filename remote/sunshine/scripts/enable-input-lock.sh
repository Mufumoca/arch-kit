#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "请使用 sudo 运行此脚本：sudo $0"
  exit 1
fi

cat > /etc/udev/rules.d/61-sunshine-input-guard.rules << 'RULE'
# Allow active local seat user (uaccess) to exclusively grab physical keyboards/mice
# during Sunshine remote control (RDP-style input isolation), excluding virtual hid devices.
SUBSYSTEM=="input", KERNEL=="event*", ATTRS{phys}=="?*", TAG+="uaccess"
RULE
udevadm control --reload-rules
udevadm trigger --subsystem-match=input

echo "✅ 已允许当前登录用户独占本机键鼠，立即生效。下次远程连入时，本机键鼠会停用。"
