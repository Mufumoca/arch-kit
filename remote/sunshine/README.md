# Sunshine remote desktop

Use a niri desktop remotely through Moonlight. Connecting, locking and disconnecting are modelled on Windows Remote Desktop.

- **Connecting**: a virtual display is turned on at the client's resolution and all workspaces move there, so you see exactly the desktop you were using on the computer
- **Local screen**: during a remote session it shows a privacy screen saying the computer is in remote use, without exposing the desktop. The local keyboard and mouse are blocked
- **Works while locked**: the client sees the real lock screen, and the workspaces move over once you enter the password
- **Disconnecting**: the workspaces move back and the screen is locked. Only once the lock is confirmed does the privacy screen go away and local input come back. If locking fails, the privacy screen stays
- **Taking over locally**: press Ctrl+Alt+U and enter the root password to end the remote session and return to the desktop. If the session is locked, this goes straight to the local lock screen
- **Reachable after boot** (optional): logs in automatically and locks right away, which brings Sunshine online

The text on the privacy screen is in Chinese.

## Usage

Run in this folder:

```sh
./remote apply      # back up, then install; run it again to update
./remote status     # show the current state and which root steps are still missing
./remote restore    # restore
```

The virtual display needs a connector with **nothing plugged in**, HDMI-A-1 by default. `niri msg outputs` lists the names; if yours differ, set them:

```sh
./remote apply --virtual HDMI-A-2 --physical DP-1
```

Then run the steps that need root; `apply` lists the ones still missing:

```sh
sudo ~/.config/sunshine/scripts/enable-virtual-display.sh HDMI-A-1   # virtual display, needs a reboot
sudo ~/.config/sunshine/scripts/enable-input-lock.sh                 # allow blocking the local keyboard and mouse
sudo ~/.config/sunshine/scripts/enable-boot-autologin.sh             # optional: log in and lock at boot
```

Finally enable Sunshine, then open <https://127.0.0.1:47990> on the computer to create an account and pair:

```sh
systemctl --user enable sunshine
systemctl --user restart sunshine
```

To see what the privacy screen looks like (Esc closes it):

```sh
python3 ~/.config/sunshine/scripts/niri-display.py preview
```

## Requirements

- niri, Sunshine, Quickshell and Python 3 on x86_64
- A way to lock the screen by command: the lock command set in DankMaterialShell is tried first, then DMS's own lock screen, then `loginctl lock-session`
- The virtual display script only supports mkinitcpio + GRUB; the autologin script only supports greetd
- The root account needs a password, or Ctrl+Alt+U cannot verify anything. The password is read with a US keyboard layout

The font is Source Han Sans, with the system default as a fallback.

So far this has only been used on one computer (niri 26.04, Sunshine 2026.914). Connecting, disconnecting and connecting while locked have all been done for real. The lock after boot autologin has not been verified with a reboot yet, so be at the computer for the first one.

## Using Cmd as Super on a Mac

Turn on "Capture system keyboard shortcuts" in the Moonlight settings. Without it, Cmd never reaches this side.

## What it changes

| Location | Change |
|---|---|
| `~/.config/sunshine/sunshine.conf` | The capture method and captured display are set to the values used here; your own `global_prep_cmd` is kept and one entry is added; the rest is only written if you have not set it |
| `~/.config/sunshine/` | Adds `scripts/`, `curtain/`, `edid/` and `outputs.json` |
| `~/.config/systemd/user/app-dev.lizardbyte.app.Sunshine.service.d/` | Adds `restore-display.conf`, which locks and restores the console if Sunshine stops or crashes |
| `~/.config/niri/sunshine-virtual.kdl` | New; keeps the virtual display off by default |
| `~/.config/niri/config.kdl` | Adds one include line at the end, unless it is already there |
| `/etc/default/grub`, `/etc/mkinitcpio.conf`, `/usr/lib/firmware/edid/` | `enable-virtual-display.sh` adds kernel arguments and the EDID |
| `/etc/udev/rules.d/61-sunshine-input-guard.rules` | Added by `enable-input-lock.sh` |
| `/etc/greetd/config.toml` | `enable-boot-autologin.sh` adds `[initial_session]` |

`restore` undoes the changes in your home folder; the ones in `/etc` are undone by the matching `disable-*.sh`. A backup from before each run is in `~/.local/state/arch-kit/backups/`.

Sunshine's account, certificates and pairings also live in `~/.config/sunshine/`. The scripts do not read or back them up. Do not commit that whole folder to a repo.

## Troubleshooting

Logs are in `~/.config/sunshine/`: `niri-display.log` (displays, workspaces, locking), `input-guard.log` (keyboard and mouse) and `curtain.log` (privacy screen).

If the local screen is stuck on the privacy screen, log in on a TTY and run this; it locks the session and restores the console:

```sh
python3 ~/.config/sunshine/scripts/niri-display.py restore
```

## Layout

```
remote                        installer
sunshine.conf                 Sunshine config template
scripts/niri-display.py       connecting, disconnecting, locking and workspaces
scripts/input-guard.py        blocks the local keyboard and mouse, reads Ctrl+Alt+U
scripts/enable-*, disable-*   steps that need root, and how to undo them
curtain/                      privacy screen
edid/                         EDID of the virtual display
niri/, systemd/               the matching config snippets
```
