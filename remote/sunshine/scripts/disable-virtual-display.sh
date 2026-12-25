#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "请使用 sudo 运行此脚本：sudo $0"
  exit 1
fi

echo "[1/3] 清理 /etc/mkinitcpio.conf 和 /etc/default/grub ..."
python3 - << 'PY'
import re
from pathlib import Path

edid = "/usr/lib/firmware/edid/sunshine-virtual.bin"

p = Path("/etc/mkinitcpio.conf")
text = p.read_text(encoding="utf-8")
p.write_text(
    re.sub(r"^FILES=\(([^)]*)\)", lambda m: f"FILES=({' '.join(x for x in m.group(1).split() if x != edid)})", text, count=1, flags=re.M),
    encoding="utf-8",
)

p = Path("/etc/default/grub")
text = p.read_text(encoding="utf-8")


def drop_args(m):
    tokens = m.group(1).split()
    ours = re.findall(r"drm\.edid_firmware=([^:\s]+):edid/sunshine-virtual\.bin", m.group(1))
    drop = {f"drm.edid_firmware={o}:edid/sunshine-virtual.bin" for o in ours} | {f"video={o}:e" for o in ours}
    return f'GRUB_CMDLINE_LINUX_DEFAULT="{" ".join(t for t in tokens if t not in drop)}"'


p.write_text(re.sub(r'^GRUB_CMDLINE_LINUX_DEFAULT="([^"]*)"', drop_args, text, count=1, flags=re.M), encoding="utf-8")
PY
rm -f /usr/lib/firmware/edid/sunshine-virtual.bin

echo "[2/3] 重新生成 initramfs ..."
mkinitcpio -P

echo "[3/3] 重新生成 GRUB 配置 ..."
grub-mkconfig -o /boot/grub/grub.cfg
echo "✅ 已移除虚拟显示器，重启后生效。"
