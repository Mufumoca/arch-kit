#!/usr/bin/env bash
# 由 niri 启动（sunshine-virtual.kdl）：自动登录后立即锁屏并确认锁上，之后保证至少有一块屏可供 Sunshine 采集。
exec /usr/bin/python3 "$(dirname "$(readlink -f "$0")")/niri-display.py" boot
