#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "请使用 sudo 运行此脚本：sudo $0"
  exit 1
fi

rm -f /etc/udev/rules.d/61-sunshine-input-guard.rules
udevadm control --reload-rules
udevadm trigger --subsystem-match=input
echo "✅ 已移除本机键鼠的 udev 规则。"
