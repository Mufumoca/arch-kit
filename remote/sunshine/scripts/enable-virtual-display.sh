#!/usr/bin/env bash
# 用法：sudo enable-virtual-display.sh [输出名]，默认 HDMI-A-1。要选一个没有插线的接口。
set -euo pipefail

OUTPUT="${1:-HDMI-A-1}"
EDID_SRC="$(dirname "$(readlink -f "$0")")/../edid/sunshine-virtual.bin"
EDID_DST="/usr/lib/firmware/edid/sunshine-virtual.bin"

if [[ $EUID -ne 0 ]]; then
  echo "请使用 sudo 运行此脚本：sudo $0"
  exit 1
fi
if [[ ! "$OUTPUT" =~ ^[A-Za-z]+(-[A-Z])?-[0-9]+$ ]]; then
  echo "输出名不对：$OUTPUT（应该像 HDMI-A-1）"
  exit 1
fi
for f in "$EDID_SRC" /etc/mkinitcpio.conf /etc/default/grub; do
  if [[ ! -f "$f" ]]; then
    echo "找不到 $f，未做改动。此脚本只支持 mkinitcpio + GRUB。"
    exit 1
  fi
done
if ! grep -q '^GRUB_CMDLINE_LINUX_DEFAULT="' /etc/default/grub; then
  echo "/etc/default/grub 里没有 GRUB_CMDLINE_LINUX_DEFAULT=\"…\"，未做改动。"
  exit 1
fi

echo "[1/4] 安装虚拟显示器 EDID ..."
install -Dm644 "$EDID_SRC" "$EDID_DST"

echo "[2/4] 更新 /etc/mkinitcpio.conf 和 /etc/default/grub（原文件备份为 .bak-sunshine）..."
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

echo "[3/4] 重新生成 initramfs ..."
mkinitcpio -P

echo "[4/4] 重新生成 GRUB 配置 ..."
grub-mkconfig -o /boot/grub/grub.cfg

echo "✅ 虚拟显示器 $OUTPUT 已配置，重启后生效。平时它是关着的，远程连入时才打开。"
