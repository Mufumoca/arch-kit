#!/usr/bin/env bash
# Started by niri (sunshine-virtual.kdl): locks right after autologin and confirms it, then keeps at least one output alive for Sunshine to capture.
exec /usr/bin/python3 "$(dirname "$(readlink -f "$0")")/niri-display.py" boot
