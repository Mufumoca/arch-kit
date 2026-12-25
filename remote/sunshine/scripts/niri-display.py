#!/usr/bin/env python3
"""Sunshine global_prep_cmd helper for Niri: virtual display + RDP-style console lock.

Commands:
  niri-display.py apply [--width W --height H --fps FPS]   (Sunshine "do")
  niri-display.py restore [--close-paused] [--no-lock]     (Sunshine "undo" / disconnect)
  niri-display.py disconnect                               (end remote session, no lock)
  niri-display.py sync-workspaces                          (pull all workspaces to the stream)
  niri-display.py boot                                     (lock after autologin, then watch outputs)
  niri-display.py focus-curtain | relock-input | stop-curtain
  niri-display.py curtain                                  (put the privacy screen back up)
  niri-display.py verify-root-disconnect                   (root password on stdin)
  niri-display.py preview [--seconds N]                    (show the privacy screen, Esc closes)

Two niri/DMS behaviours everything below depends on:
  - While the session is locked niri silently drops window/workspace/focus actions and still
    answers "Handled", so workspaces can only be moved after the unlock, and must be verified.
  - `dms ipc call` exits 0 even when the target does not exist, and DMS `isLocked` is always
    false with a custom locker. Only logind's LockedHint (set by niri itself) is trusted.
"""

import argparse
import fcntl
import glob
import json
import os
import pty
import select
import signal
import socket
import subprocess
import sys
import time
from datetime import datetime
from pathlib import Path

CONFIG_DIR = Path.home() / ".config" / "sunshine"
STATE_FILE = CONFIG_DIR / "niri-display-state.json"
LOCK_FILE = CONFIG_DIR / "restore.lock"
CURTAIN_DIR = CONFIG_DIR / "curtain"
GUARD_SCRIPT = CONFIG_DIR / "scripts" / "input-guard.py"
SUNSHINE_LOG = CONFIG_DIR / "sunshine.log"
LOG_FILE = CONFIG_DIR / "niri-display.log"
GUARD_PATTERN = f"^/usr/bin/python3 {GUARD_SCRIPT}"
CURTAIN_PATTERN = f"^(/usr/bin/)?qs -p {CURTAIN_DIR}$"
BOOT_MARKER = CONFIG_DIR / "boot-locked"
DMS_SETTINGS = Path.home() / ".config" / "dms" / "settings.json"
GREETD_CONFIG = Path("/etc/greetd/config.toml")


def output_names() -> tuple[str, str]:
    """(virtual, physical) output names, written by the installer."""
    try:
        names = json.loads((CONFIG_DIR / "outputs.json").read_text(encoding="utf-8"))
        return names["virtual"], names["physical"]
    except (OSError, ValueError, KeyError, TypeError):
        return "HDMI-A-1", "DP-1"


VIRTUAL_OUTPUT, FALLBACK_PHYSICAL = output_names()


def log(msg: str) -> None:
    ts = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    line = f"[{ts}] {msg}\n"
    try:
        CONFIG_DIR.mkdir(parents=True, exist_ok=True)
        with LOG_FILE.open("a", encoding="utf-8") as f:
            f.write(line)
    except OSError:
        pass


def build_env() -> dict[str, str]:
    env = os.environ.copy()
    runtime_dir = env.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
    env["XDG_RUNTIME_DIR"] = runtime_dir

    sock = env.get("NIRI_SOCKET")
    if not sock or not os.path.exists(sock):
        candidates = sorted(
            glob.glob(os.path.join(runtime_dir, "niri.*.sock")),
            key=lambda p: os.path.getmtime(p),
            reverse=True,
        )
        if candidates:
            env["NIRI_SOCKET"] = candidates[0]

    if not env.get("WAYLAND_DISPLAY"):
        wl_candidates = sorted(glob.glob(os.path.join(runtime_dir, "wayland-*")))
        wl_candidates = [p for p in wl_candidates if not p.endswith(".lock")]
        if wl_candidates:
            env["WAYLAND_DISPLAY"] = os.path.basename(wl_candidates[0])

    return env


def run_cmd(cmd: list[str], env: dict[str, str]) -> subprocess.CompletedProcess:
    res = subprocess.run(cmd, env=env, capture_output=True, text=True)
    if res.returncode != 0:
        log(f"Command failed ({res.returncode}): {' '.join(cmd)} | stderr={res.stderr.strip()}")
    else:
        log(f"Command ok: {' '.join(cmd)}")
    return res


def run_niri(args: list[str], env: dict[str, str]) -> subprocess.CompletedProcess:
    return run_cmd(["niri", "msg", *args], env)


def niri_ipc(request: object, env: dict[str, str]) -> dict | None:
    """Send one request over niri's socket. Returns the Ok payload, or None on failure."""
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.settimeout(3.0)
            s.connect(env.get("NIRI_SOCKET", ""))
            s.sendall(json.dumps(request).encode("utf-8") + b"\n")
            with s.makefile("r", encoding="utf-8") as f:
                reply = json.loads(f.readline())
    except (OSError, ValueError) as e:
        log(f"niri IPC failed for {request}: {e}")
        return None
    if "Ok" not in reply:
        log(f"niri IPC error for {request}: {reply}")
        return None
    ok = reply["Ok"]
    return ok if isinstance(ok, dict) else {}


def niri_action(env: dict[str, str], name: str, **fields: object) -> None:
    niri_ipc({"Action": {name: fields}}, env)


def get_outputs(env: dict[str, str]) -> dict:
    return (niri_ipc("Outputs", env) or {}).get("Outputs") or {}


def get_workspaces(env: dict[str, str]) -> list[dict]:
    return (niri_ipc("Workspaces", env) or {}).get("Workspaces") or []


def is_active(outputs: dict, name: str) -> bool:
    return bool((outputs.get(name) or {}).get("logical"))


def active_physical(outputs: dict) -> list[str]:
    return [n for n in outputs if n != VIRTUAL_OUTPUT and is_active(outputs, n)]


def is_session_locked() -> bool:
    """Ask logind; niri sets LockedHint itself, whichever lock screen is in use."""
    uid = str(os.getuid())
    sid = subprocess.run(
        ["loginctl", "show-user", uid, "-p", "Display", "--value"], capture_output=True, text=True
    ).stdout.strip() or os.environ.get("XDG_SESSION_ID", "")
    res = subprocess.run(
        ["loginctl", "show-session", sid, "-p", "LockedHint", "--value"], capture_output=True, text=True
    )
    return res.stdout.strip() == "yes"


def migrate_workspaces(env: dict[str, str], dst: str, from_virtual: bool) -> bool:
    """Move every non-empty/named workspace onto `dst`, keeping order and focus.

    Returns True only once niri reports that nothing is left behind.
    """

    def left_behind(w: dict) -> bool:
        out = w.get("output")
        if not out or out == dst or (out == VIRTUAL_OUTPUT) != from_virtual:
            return False
        return w.get("active_window_id") is not None or bool(w.get("name"))

    before = sorted(get_workspaces(env), key=lambda w: (str(w.get("output")), int(w.get("idx", 0))))
    moving = [w for w in before if left_behind(w)]
    if not moving:
        return True
    if is_session_locked():
        log(f"Session is locked; {len(moving)} workspace(s) stay put until it is unlocked.")
        return False

    # Keep the user's current workspace in front; a fresh empty one does not count.
    focused = next((w for w in before if w.get("is_focused") and w.get("active_window_id") is not None), None)
    if focused is None:
        focused = next((w for w in moving if w.get("is_active")), moving[0])
    staying = [w for w in before if w.get("output") == dst and w.get("active_window_id") is not None]

    niri_action(env, "FocusMonitor", output=dst)
    for w in moving:
        niri_action(env, "MoveWorkspaceToMonitor", output=dst, reference={"Id": w["id"]})
    for index, w in enumerate(moving + staying, start=1):
        niri_action(env, "MoveWorkspaceToIndex", index=index, reference={"Id": w["id"]})
    niri_action(env, "FocusWorkspace", reference={"Id": focused["id"]})

    rest: list[dict] = moving
    for _ in range(20):
        rest = [w for w in get_workspaces(env) if left_behind(w)]
        if not rest:
            log(f"Moved {len(moving)} workspace(s) to {dst}.")
            return True
        time.sleep(0.05)
    log(f"{len(rest)} of {len(moving)} workspace(s) did not move to {dst}.")
    return False


def sync_workspaces(env: dict[str, str]) -> bool:
    if not is_active(get_outputs(env), VIRTUAL_OUTPUT):
        log("sync-workspaces: virtual output is off, nothing to do.")
        return False
    return migrate_workspaces(env, VIRTUAL_OUTPUT, from_virtual=False)


def get_focused_output_name(env: dict[str, str]) -> str | None:
    res = run_niri(["--json", "focused-output"], env)
    if res.returncode != 0:
        return None
    try:
        data = json.loads(res.stdout)
        return data.get("name") if isinstance(data, dict) else None
    except json.JSONDecodeError:
        return None


def fmt_mode(width: int, height: int, refresh_mhz: int) -> str:
    return f"{width}x{height}@{refresh_mhz / 1000:.3f}"


def find_best_edid_mode(modes: list[dict], width: int, height: int, fps: float) -> dict | None:
    same_res = [m for m in modes if m.get("width") == width and m.get("height") == height]
    if not same_res:
        return None
    ge_modes = [m for m in same_res if (m["refresh_rate"] / 1000.0) >= (fps - 0.5)]
    if ge_modes:
        return min(ge_modes, key=lambda m: abs((m["refresh_rate"] / 1000.0) - fps))
    return max(same_res, key=lambda m: m["refresh_rate"])


def choose_scale(width: int, height: int) -> float:
    override = os.environ.get("SUNSHINE_VIRTUAL_SCALE")
    if override:
        try:
            return float(override)
        except ValueError:
            pass
    if width >= 2800 or height >= 1750:
        return 1.5
    if width >= 2300 or height >= 1350:
        return 1.25
    return 1.0


def set_output_resolution(out_name: str, out_info: dict, target_w: int, target_h: int, target_fps: float, env: dict[str, str]) -> bool:
    modes = out_info.get("modes") or []
    edid_match = find_best_edid_mode(modes, target_w, target_h, target_fps)

    if edid_match is not None:
        edid_fps = edid_match["refresh_rate"] / 1000.0
        if abs(edid_fps - target_fps) <= 2.0:
            mode_str = fmt_mode(edid_match["width"], edid_match["height"], edid_match["refresh_rate"])
            return run_niri(["output", out_name, "mode", mode_str], env).returncode == 0
        custom_str = f"{target_w}x{target_h}@{target_fps:g}"
        if run_niri(["output", out_name, "custom-mode", custom_str], env).returncode == 0:
            return True
        mode_str = fmt_mode(edid_match["width"], edid_match["height"], edid_match["refresh_rate"])
        return run_niri(["output", out_name, "mode", mode_str], env).returncode == 0

    custom_str = f"{target_w}x{target_h}@{target_fps:g}"
    return run_niri(["output", out_name, "custom-mode", custom_str], env).returncode == 0


def stop_input_guard() -> None:
    """Returns once the devices are released: a new guard cannot grab them before that."""
    subprocess.run(["pkill", "-f", GUARD_PATTERN], capture_output=True)
    for _ in range(80):
        if subprocess.run(["pgrep", "-f", GUARD_PATTERN], capture_output=True).returncode:
            return
        time.sleep(0.05)
    log("input-guard did not exit within 4 s.")


def start_input_guard(env: dict[str, str]) -> None:
    stop_input_guard()
    # Own scope, so the keyboard/mouse grab survives Sunshine being stopped until the screen is locked.
    cmd = ["systemd-run", "--user", "--scope", "--quiet", "/usr/bin/python3", str(GUARD_SCRIPT)]
    if SUNSHINE_LOG.exists():
        st = SUNSHINE_LOG.stat()
        cmd.extend(["--log-offset", str(st.st_size), "--log-inode", str(st.st_ino)])
    try:
        proc = subprocess.Popen(
            cmd, env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True
        )
        log(f"Started input-guard pid={proc.pid}")
    except OSError as e:
        log(f"Failed to start input-guard: {e}")


def stop_curtain() -> None:
    subprocess.run(["pkill", "-f", CURTAIN_PATTERN], capture_output=True)


def wait_curtain(env: dict[str, str]) -> None:
    for _ in range(30):
        layers = (niri_ipc("Layers", env) or {}).get("Layers") or []
        if any(layer.get("namespace") == "sunshine-remote-curtain" for layer in layers):
            return
        time.sleep(0.05)
    log("Curtain did not show up in time.")


def start_curtain(env: dict[str, str]) -> None:
    stop_curtain()
    curtain_env = env.copy()
    curtain_env["CURTAIN_VIRTUAL_OUTPUT"] = VIRTUAL_OUTPUT
    curtain_env["CURTAIN_CLIENT"] = env.get("SUNSHINE_CLIENT_NAME", "")
    curtain_env["CURTAIN_SINCE"] = str((load_state() or {}).get("since", ""))
    try:
        with (CONFIG_DIR / "curtain.log").open("a", encoding="utf-8") as log_fh:
            proc = subprocess.Popen(
                ["systemd-run", "--user", "--scope", "--quiet", "qs", "-p", str(CURTAIN_DIR)],
                env=curtain_env,
                stdout=log_fh,
                stderr=log_fh,
                start_new_session=True,
            )
        log(f"Started curtain pid={proc.pid}")
    except OSError as e:
        log(f"Failed to launch quickshell curtain: {e}")


def curtain_ipc(env: dict[str, str], *args: str) -> str:
    # By pid: a preview is the same config and could otherwise receive the call.
    pid = subprocess.run(["pgrep", "-n", "-f", CURTAIN_PATTERN], capture_output=True, text=True).stdout.strip()
    if not pid:
        log(f"No curtain running for: {' '.join(args)}")
        return ""
    return run_cmd(["qs", "ipc", "--pid", pid, "call", "curtain", *args], env).stdout.strip()


def wait_locked(seconds: float) -> bool:
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        if is_session_locked():
            return True
        time.sleep(0.1)
    return False


def lock_session(env: dict[str, str]) -> bool:
    """Engage the real session lock and return True only once niri confirms it."""
    if is_session_locked():
        return True
    try:
        custom = json.loads(DMS_SETTINGS.read_text(encoding="utf-8")).get("customPowerActionLock") or ""
    except (OSError, ValueError):
        custom = ""

    attempts = []
    if custom:
        # Own scope: when we run inside sunshine.service its cgroup gets killed on stop, and a
        # dead lock client would leave a locked session without a password box.
        attempts.append(["systemd-run", "--user", "--scope", "--quiet", "sh", "-c", custom])
    attempts.append(["dms", "ipc", "call", "lock", "lock"])
    attempts.append(["loginctl", "lock-session"])
    for cmd in attempts:
        try:
            subprocess.run(cmd, env=env, capture_output=True, timeout=5.0)
        except (OSError, subprocess.TimeoutExpired) as e:
            log(f"Lock command failed: {cmd}: {e}")
            continue
        if wait_locked(4.0):
            log(f"Session locked via {cmd[0]}.")
            return True
        log(f"Not locked after: {' '.join(cmd)}")
    return False


def verify_root_password(password: str) -> bool:
    """Verify the system root password via PAM (`su -c true root`) using a PTY."""
    if not password:
        return False

    master_fd, slave_fd = pty.openpty()
    su_env = os.environ.copy()
    su_env["LC_ALL"] = "C"
    su_env["LANG"] = "C"
    proc = None
    try:
        proc = subprocess.Popen(
            ["/usr/bin/su", "-c", "true", "root"],
            stdin=slave_fd,
            stdout=slave_fd,
            stderr=slave_fd,
            env=su_env,
            close_fds=True,
            start_new_session=True,
        )
        os.close(slave_fd)
        slave_fd = -1

        sent = False
        buf = b""
        deadline = time.monotonic() + 8.0
        while time.monotonic() < deadline:
            if proc.poll() is not None:
                break
            r, _, _ = select.select([master_fd], [], [], 0.15)
            if r:
                try:
                    chunk = os.read(master_fd, 1024)
                    if not chunk:
                        break
                    buf += chunk
                except OSError:
                    break
                if not sent and (b":" in buf or b"Password" in buf or b"password" in buf):
                    os.write(master_fd, (password + "\n").encode("utf-8"))
                    sent = True
            elif not sent and (time.monotonic() + 7.2) < deadline:
                os.write(master_fd, (password + "\n").encode("utf-8"))
                sent = True

        rc = proc.wait(timeout=5.0)
        return rc == 0
    except Exception as e:
        log(f"Root password verification error: {e}")
        if proc and proc.poll() is None:
            proc.kill()
        return False
    finally:
        if slave_fd >= 0:
            try:
                os.close(slave_fd)
            except OSError:
                pass
        try:
            os.close(master_fd)
        except OSError:
            pass


def boot_id() -> str:
    return Path("/proc/sys/kernel/random/boot_id").read_text(encoding="utf-8").strip()


def load_state() -> dict | None:
    """Session state, or None. State left over from before a reboot/power loss is dropped."""
    try:
        state = json.loads(STATE_FILE.read_text(encoding="utf-8"))
        saved = state.get("boot_id")
        if saved:
            stale = saved != boot_id()
        else:
            stale = STATE_FILE.stat().st_mtime < time.time() - time.clock_gettime(time.CLOCK_BOOTTIME)
    except FileNotFoundError:
        return None
    except (OSError, ValueError, AttributeError) as e:
        log(f"Dropping unreadable state file: {e}")
        STATE_FILE.unlink(missing_ok=True)
        return None
    if stale:
        log("Dropping state file from a previous boot.")
        STATE_FILE.unlink(missing_ok=True)
        return None
    return state


def save_state(state: dict) -> None:
    state["boot_id"] = boot_id()
    tmp = STATE_FILE.with_suffix(".tmp")
    tmp.write_text(json.dumps(state, indent=2), encoding="utf-8")
    tmp.replace(STATE_FILE)
    log(f"Saved session state: {state}")


def apply_mode(args: argparse.Namespace) -> int:
    CONFIG_DIR.mkdir(parents=True, exist_ok=True)
    with LOCK_FILE.open("w", encoding="utf-8") as lock_fh:
        fcntl.flock(lock_fh.fileno(), fcntl.LOCK_EX)
        return _apply_mode_locked(args)


def _apply_mode_locked(args: argparse.Namespace) -> int:
    env = build_env()
    outputs = get_outputs(env)
    if not outputs:
        log("No Niri outputs found; skipping.")
        return 0

    raw_w = args.width or os.environ.get("SUNSHINE_CLIENT_WIDTH")
    raw_h = args.height or os.environ.get("SUNSHINE_CLIENT_HEIGHT")
    raw_fps = args.fps or os.environ.get("SUNSHINE_CLIENT_FPS")

    target_w = int(raw_w) if raw_w else 1920
    target_h = int(raw_h) if raw_h else 1080
    target_fps = float(raw_fps) if raw_fps else 60.0
    mode_label = f"{target_w} × {target_h} · {target_fps:g} Hz"

    if VIRTUAL_OUTPUT in outputs:
        state = load_state()
        if state is None:
            focused_before = get_focused_output_name(env) or FALLBACK_PHYSICAL
            state = {
                "strategy": "virtual",
                "virtual_output": VIRTUAL_OUTPUT,
                "return_output": focused_before if focused_before != VIRTUAL_OUTPUT else FALLBACK_PHYSICAL,
                "physical_positions": {
                    n: [int(outputs[n]["logical"]["x"]), int(outputs[n]["logical"]["y"])]
                    for n in active_physical(outputs)
                },
            }
        state["since"] = int(time.time())
        save_state(state)

        # Cover the physical screens before anything moves on them.
        start_curtain(env)
        if active_physical(outputs):
            wait_curtain(env)

        log(f"Enabling virtual output {VIRTUAL_OUTPUT} for {mode_label}")
        run_niri(["output", VIRTUAL_OUTPUT, "on"], env)
        for _ in range(30):
            outputs = get_outputs(env)
            if is_active(outputs, VIRTUAL_OUTPUT):
                break
            time.sleep(0.1)
        set_output_resolution(VIRTUAL_OUTPUT, outputs.get(VIRTUAL_OUTPUT, {}), target_w, target_h, target_fps, env)
        scale = choose_scale(target_w, target_h)
        run_niri(["output", VIRTUAL_OUTPUT, "scale", f"{scale:g}"], env)
        run_niri(["output", VIRTUAL_OUTPUT, "position", "set", "0", "0"], env)
        time.sleep(0.15)
        outputs = get_outputs(env)
        virt_logical = (outputs.get(VIRTUAL_OUTPUT) or {}).get("logical") or {}
        virt_w = int(virt_logical.get("width", round(target_w / scale)))
        virt_h = int(virt_logical.get("height", round(target_h / scale)))

        # Park physical outputs diagonally with a gap so the remote pointer cannot reach them.
        gap_x = virt_w + 120
        gap_y = virt_h + 120
        for name in active_physical(outputs):
            run_niri(["output", name, "position", "set", str(gap_x), str(gap_y)], env)
            gap_x += int(outputs[name]["logical"].get("width", 1920)) + 120

        # If the session is locked it stays locked: the real lock screen shows up on the virtual
        # output and takes the password there. input-guard moves the workspaces after the unlock.
        if not is_session_locked():
            sync_workspaces(env)
        start_input_guard(env)
        time.sleep(0.6)
        return 0

    phys_name = FALLBACK_PHYSICAL if (FALLBACK_PHYSICAL in outputs and outputs[FALLBACK_PHYSICAL].get("current_mode") is not None) else None
    if not phys_name:
        for name, info in outputs.items():
            if info.get("current_mode") is not None:
                phys_name = name
                break
    if not phys_name:
        log("No active physical output found.")
        return 0

    out_info = outputs[phys_name]
    modes = out_info.get("modes") or []
    cur_idx = out_info.get("current_mode")
    cur_mode = modes[cur_idx] if (cur_idx is not None and 0 <= cur_idx < len(modes)) else None
    cur_scale = (out_info.get("logical") or {}).get("scale")

    if load_state() is None and cur_mode is not None:
        state = {
            "strategy": "physical",
            "output": phys_name,
            "width": cur_mode["width"],
            "height": cur_mode["height"],
            "refresh_rate": cur_mode["refresh_rate"],
            "is_custom_mode": bool(out_info.get("is_custom_mode", False)),
            "scale": cur_scale,
        }
        save_state(state)

    switched = set_output_resolution(phys_name, out_info, target_w, target_h, target_fps, env)
    if switched and target_h <= 1080 and cur_scale is not None and float(cur_scale) != 1.0:
        run_niri(["output", phys_name, "scale", "1.0"], env)
    if switched:
        time.sleep(0.5)
    return 0


def restore_mode(close_paused: bool = False, lock_screen: bool = True) -> int:
    CONFIG_DIR.mkdir(parents=True, exist_ok=True)
    with LOCK_FILE.open("w", encoding="utf-8") as lock_fh:
        fcntl.flock(lock_fh.fileno(), fcntl.LOCK_EX)
        _restore_mode_locked(lock_screen=lock_screen)
    # Only after the flock is released: stopping Sunshine runs its undo command and ExecStopPost,
    # which call `restore` again and would otherwise block on us until systemd kills them.
    if close_paused:
        time.sleep(1.0)
        if not undo_ran_after_disconnect():
            log("Client left without quitting the app; restarting Sunshine to end the paused session.")
            run_cmd(["systemctl", "--user", "restart", "sunshine"], build_env())
    return 0


def undo_ran_after_disconnect() -> bool:
    try:
        text = SUNSHINE_LOG.read_text(encoding="utf-8", errors="ignore")
    except OSError:
        return False
    return "Executing Undo Cmd" in text.rpartition("CLIENT DISCONNECTED")[2]


def _restore_mode_locked(lock_screen: bool) -> None:
    """End the remote session. Idempotent: without an active session it only cleans up."""
    env = build_env()
    state = load_state()
    outputs = get_outputs(env)
    if state is None or not outputs:
        STATE_FILE.unlink(missing_ok=True)
        stop_input_guard()
        stop_curtain()
        log("Restore: no active session, cleaned up.")
        return

    # Same order as RDP: give the windows back, lock the console, and only then uncover the
    # screen and hand keyboard and mouse back.
    virtual = state.get("strategy") == "virtual"
    ret_out = state.get("return_output", FALLBACK_PHYSICAL)
    physical = active_physical(outputs)
    if ret_out not in physical and physical:
        ret_out = physical[0]
    if virtual and physical:
        migrate_workspaces(env, ret_out, from_virtual=True)

    if lock_screen:
        curtain_ipc(env, "phase", "ending")
    locked = lock_session(env) if lock_screen else True

    if virtual:
        if physical:
            run_niri(["output", VIRTUAL_OUTPUT, "off"], env)
            time.sleep(0.2)
            for name, pos in (state.get("physical_positions") or {}).items():
                if name in physical and isinstance(pos, list) and len(pos) == 2:
                    run_niri(["output", name, "position", "set", str(pos[0]), str(pos[1])], env)
            niri_action(env, "FocusMonitor", output=ret_out)
        else:
            log("No physical output is active; keeping the virtual one so Sunshine stays reachable.")
    else:
        out_name = state.get("output", FALLBACK_PHYSICAL)
        width, height, refresh_rate = state.get("width"), state.get("height"), state.get("refresh_rate")
        if width and height and refresh_rate:
            mode_str = fmt_mode(int(width), int(height), int(refresh_rate))
            run_niri(["output", out_name, "custom-mode" if state.get("is_custom_mode") else "mode", mode_str], env)
        if state.get("scale") is not None:
            run_niri(["output", out_name, "scale", f"{state['scale']:g}"], env)

    STATE_FILE.unlink(missing_ok=True)
    stop_input_guard()
    if locked:
        stop_curtain()
        log("Remote session ended, console restored.")
    else:
        # Never uncover an unlocked desktop: leave the curtain up asking for the root password.
        log("ERROR: could not lock the session; leaving the curtain up.")
        curtain_ipc(env, "phase", "lockFailed")
        curtain_ipc(env, "openUnlock")


def lock_after_autologin(env: dict[str, str]) -> None:
    """greetd logs in without a password once per boot; put the lock screen up right away."""
    try:
        autologin = any(
            line.strip() == "[initial_session]" for line in GREETD_CONFIG.read_text(encoding="utf-8").splitlines()
        )
        done = BOOT_MARKER.exists() and BOOT_MARKER.read_text(encoding="utf-8").strip() == boot_id()
    except OSError as e:
        log(f"boot: {e}; locking to be safe.")
        autologin, done = True, False
    if not autologin or done:
        return
    for _ in range(20):
        if lock_session(env):
            BOOT_MARKER.write_text(boot_id(), encoding="utf-8")
            log("boot: session locked after autologin.")
            return
        time.sleep(0.5)
    log("ERROR: boot: could not lock the session after autologin.")


def boot() -> int:
    """Started by niri: lock, then keep at least one output alive for Sunshine.

    Sunshine probes its encoders before running our `apply`, so with the monitor unplugged or
    switched off (zero outputs) a client could never connect.
    """
    env = build_env()
    load_state()
    lock_after_autologin(env)
    settle_until = time.monotonic() + 15
    enabled_by_us = False
    failures = 0
    while failures < 5:
        outputs = get_outputs(env)
        failures = 0 if outputs else failures + 1
        if outputs and load_state() is None:
            virtual_on = is_active(outputs, VIRTUAL_OUTPUT)
            if not active_physical(outputs):
                if not virtual_on and VIRTUAL_OUTPUT in outputs:
                    log("No active output; enabling the virtual one so Sunshine stays reachable.")
                    run_niri(["output", VIRTUAL_OUTPUT, "on"], env)
                enabled_by_us = True
            elif virtual_on and (enabled_by_us or time.monotonic() < settle_until):
                log("Physical output available; turning the idle virtual output off.")
                run_niri(["output", VIRTUAL_OUTPUT, "off"], env)
                enabled_by_us = False
        time.sleep(1.0 if time.monotonic() < settle_until else 5.0)
    return 0


def disconnect_remote() -> int:
    log("Root password verified; disconnecting remote session and restoring local display.")
    restore_mode(close_paused=False, lock_screen=False)
    env = build_env()
    run_cmd(["systemctl", "--user", "restart", "sunshine"], env)
    return 0


def focus_curtain() -> int:
    # The curtain refuses while input-guard owns the keyboard: this bind then came from the remote.
    env = build_env()
    if curtain_ipc(env, "openUnlock") == "true":
        run_niri(["action", "focus-monitor", FALLBACK_PHYSICAL], env)
    return 0


def relock_input() -> int:
    env = build_env()
    outputs = get_outputs(env)
    if VIRTUAL_OUTPUT in outputs and outputs[VIRTUAL_OUTPUT].get("current_mode") is not None:
        run_niri(["action", "focus-monitor", VIRTUAL_OUTPUT], env)
    return 0


def handle_verify_root() -> int:
    if not verify_root_password(sys.stdin.readline().rstrip("\r\n")):
        log("Root password verification failed.")
        return 1
    return disconnect_remote()


def preview_curtain(seconds: int) -> int:
    """Separate process, so previewing during a remote session leaves the real curtain alone."""
    env = build_env()
    env.update(CURTAIN_PREVIEW="1", CURTAIN_CLIENT="Mac", CURTAIN_SINCE=str(int(time.time()) - 44 * 60))
    # "--path" rather than "-p" keeps it from matching CURTAIN_PATTERN.
    proc = subprocess.Popen(["qs", "--path", str(CURTAIN_DIR)], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        proc.wait(timeout=seconds or None)
    except subprocess.TimeoutExpired:
        proc.terminate()
        proc.wait(timeout=5)
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Niri virtual display & RDP-style lock controller for Sunshine")
    sub = parser.add_subparsers(dest="command", required=True)

    p_apply = sub.add_parser("apply")
    p_apply.add_argument("--width", type=int, default=None)
    p_apply.add_argument("--height", type=int, default=None)
    p_apply.add_argument("--fps", type=float, default=None)

    p_restore = sub.add_parser("restore")
    p_restore.add_argument("--close-paused", action="store_true")
    p_restore.add_argument("--no-lock", action="store_true")

    sub.add_parser("disconnect")
    sub.add_parser("focus-curtain")
    sub.add_parser("relock-input")
    sub.add_parser("verify-root-disconnect")
    sub.add_parser("curtain")
    sub.add_parser("boot")
    sub.add_parser("sync-workspaces")
    sub.add_parser("stop-curtain")

    p_prev = sub.add_parser("preview")
    p_prev.add_argument("--seconds", type=int, default=0)

    args = parser.parse_args()
    if args.command == "apply":
        return apply_mode(args)
    if args.command == "restore":
        return restore_mode(close_paused=args.close_paused, lock_screen=not args.no_lock)
    if args.command == "disconnect":
        return disconnect_remote()
    if args.command == "focus-curtain":
        return focus_curtain()
    if args.command == "relock-input":
        return relock_input()
    if args.command == "verify-root-disconnect":
        return handle_verify_root()
    if args.command == "curtain":
        env = build_env()
        start_curtain(env)
        wait_curtain(env)
        return 0
    if args.command == "boot":
        return boot()
    if args.command == "sync-workspaces":
        return 0 if sync_workspaces(build_env()) else 1
    if args.command == "stop-curtain":
        stop_curtain()
        return 0
    if args.command == "preview":
        return preview_curtain(args.seconds)
    return 0


if __name__ == "__main__":
    sys.exit(main())
