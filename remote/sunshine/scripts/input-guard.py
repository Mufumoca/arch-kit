#!/usr/bin/env python3
"""Physical input isolation + session watcher for Sunshine (RDP-style console lock).

Grabs the physical keyboards and pointers (EVIOCGRAB) for the whole remote session; Sunshine's
virtual devices are left alone. While running it also:
  - moves the workspaces to the stream once the session is unlocked;
  - on Ctrl+Alt+U reads the root password itself and ends the remote session. The keyboard is never
    released for this: a released keyboard could reach the unlocked desktop through niri's binds;
  - on a client disconnect starts `niri-display.py restore` and keeps the grab until that has
    locked the screen and stops this process;
  - puts the privacy screen back up if it ever dies.
"""

import argparse
import fcntl
import glob
import os
import re
import select
import signal
import struct
import subprocess
import sys
import time
from datetime import datetime
from pathlib import Path

CONFIG_DIR = Path.home() / ".config" / "sunshine"
CURTAIN_DIR = CONFIG_DIR / "curtain"
DISPLAY_SCRIPT = CONFIG_DIR / "scripts" / "niri-display.py"
SUNSHINE_LOG = CONFIG_DIR / "sunshine.log"
LOG_FILE = CONFIG_DIR / "input-guard.log"

EVIOCGRAB = 0x40044590
EVENT_STRUCT = struct.Struct("llHHI")  # x86_64 struct input_event (24 bytes)
EV_KEY = 0x01
KEY_LEFTCTRL = 29
KEY_RIGHTCTRL = 97
KEY_LEFTALT = 56
KEY_RIGHTALT = 100
KEY_U = 22
KEY_ESC = 1
KEY_BACKSPACE = 14
KEY_ENTER = (28, 96)
KEY_SHIFT = (42, 54)
KEY_CAPSLOCK = 58

# US layout, which is what niri uses here (empty xkb section).
KEYMAP: dict[int, tuple[str, str]] = {57: (" ", " ")}
for _first, _plain, _shifted in (
    (2, "1234567890-=", "!@#$%^&*()_+"),
    (16, "qwertyuiop[]", "QWERTYUIOP{}"),
    (30, "asdfghjkl;'`", 'ASDFGHJKL:"~'),
    (43, "\\zxcvbnm,./", "|ZXCVBNM<>?"),
):
    for _i, _pair in enumerate(zip(_plain, _shifted)):
        KEYMAP[_first + _i] = _pair
for _code, _char in zip((71, 72, 73, 75, 76, 77, 79, 80, 81, 82, 83, 55, 74, 78, 98), "7894561230.*-+/"):
    KEYMAP[_code] = (_char, _char)

IGNORED_NAME_KEYWORDS = (
    "libvirtualhid",
    "sunshine",
    "power button",
    "sleep button",
    "lid switch",
    "video bus",
    "pc speaker",
    "intel hid",
)


def log(msg: str) -> None:
    ts = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    try:
        CONFIG_DIR.mkdir(parents=True, exist_ok=True)
        with LOG_FILE.open("a", encoding="utf-8") as f:
            f.write(f"[{ts}] {msg}\n")
    except OSError:
        pass


def build_env() -> dict[str, str]:
    env = os.environ.copy()
    runtime_dir = env.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
    env["XDG_RUNTIME_DIR"] = runtime_dir
    if not env.get("NIRI_SOCKET") or not os.path.exists(env.get("NIRI_SOCKET", "")):
        cands = sorted(glob.glob(os.path.join(runtime_dir, "niri.*.sock")), key=os.path.getmtime, reverse=True)
        if cands:
            env["NIRI_SOCKET"] = cands[0]
    if not env.get("WAYLAND_DISPLAY"):
        wl = [p for p in sorted(glob.glob(os.path.join(runtime_dir, "wayland-*"))) if not p.endswith(".lock")]
        if wl:
            env["WAYLAND_DISPLAY"] = os.path.basename(wl[0])
    return env


def discover_physical_devices() -> tuple[list[tuple[str, str]], list[tuple[str, str]]]:
    pointers: list[tuple[str, str]] = []
    keyboards: list[tuple[str, str]] = []

    try:
        raw = Path("/proc/bus/input/devices").read_text(encoding="utf-8", errors="ignore")
    except OSError as e:
        log(f"Failed reading /proc/bus/input/devices: {e}")
        return pointers, keyboards

    for block in raw.strip().split("\n\n"):
        name = ""
        phys = ""
        handlers = ""
        for line in block.splitlines():
            if line.startswith("N: Name="):
                name = line.split("=", 1)[1].strip().strip('"')
            elif line.startswith("P: Phys="):
                phys = line.split("=", 1)[1].strip()
            elif line.startswith("H: Handlers="):
                handlers = line.split("=", 1)[1].strip()

        if not phys:
            continue
        lname = name.lower()
        if any(k in lname for k in IGNORED_NAME_KEYWORDS):
            continue

        m = re.search(r"\b(event\d+)\b", handlers)
        if not m:
            continue
        dev_path = f"/dev/input/{m.group(1)}"

        tokens = set(handlers.split())
        has_mouse = any(t.startswith("mouse") for t in tokens)
        has_kbd = "kbd" in tokens

        if has_mouse:
            pointers.append((dev_path, name))
        elif has_kbd:
            keyboards.append((dev_path, name))

    return pointers, keyboards


class LogWatcher:
    """Tracks sunshine.log from startup offset to detect CLIENT DISCONNECTED or restart."""

    def __init__(self, initial_offset: int | None = None, initial_inode: int | None = None) -> None:
        self.inode: int | None = initial_inode
        self.offset: int = initial_offset or 0
        self.start_time = time.monotonic()

        if self.inode is None and SUNSHINE_LOG.exists():
            try:
                st = SUNSHINE_LOG.stat()
                self.inode = st.st_ino
                self.offset = st.st_size
            except OSError:
                pass

    def poll(self) -> str | None:
        """Returns 'disconnected', 'restarted', or None."""
        if not SUNSHINE_LOG.exists():
            return None
        try:
            st = SUNSHINE_LOG.stat()
        except OSError:
            return None

        if self.inode is not None and st.st_ino != self.inode:
            return "restarted"
        if st.st_size < self.offset:
            return "restarted"
        if st.st_size == self.offset:
            return None

        try:
            with SUNSHINE_LOG.open("rb") as f:
                f.seek(self.offset)
                chunk = f.read().decode("utf-8", errors="ignore")
                self.offset = f.tell()
        except OSError:
            return None

        for line in chunk.splitlines():
            if "CLIENT DISCONNECTED" in line:
                return "disconnected"
            if "Sunshine version:" in line and (time.monotonic() - self.start_time) > 2.0:
                return "restarted"
        return None


def session_locked() -> bool:
    """logind's LockedHint, set by niri itself whichever lock screen is in use."""
    sid = subprocess.run(
        ["loginctl", "show-user", str(os.getuid()), "-p", "Display", "--value"], capture_output=True, text=True
    ).stdout.strip()
    res = subprocess.run(
        ["loginctl", "show-session", sid, "-p", "LockedHint", "--value"], capture_output=True, text=True
    )
    return res.stdout.strip() == "yes"


def caps_led() -> bool:
    for led in glob.glob("/sys/class/leds/*::capslock/brightness"):
        try:
            if Path(led).read_text(encoding="utf-8").strip() != "0":
                return True
        except OSError:
            pass
    return False


class InputGuard:
    def __init__(self, log_offset: int | None, log_inode: int | None) -> None:
        self.running = True
        self.pointer_fds: dict[str, int] = {}
        self.kbd_fds: dict[str, int] = {}
        self.pressed_keys: set[int] = set()
        self.perm_warned = False
        self.env = build_env()
        self.watcher = LogWatcher(log_offset, log_inode)
        self.workspaces_synced = False
        self.restore_deadline: float | None = None
        self.prompt_open = False
        self.password = ""
        self.caps = False
        self.last_key = 0.0
        self.input_reported: bool | None = None
        self.verify: subprocess.Popen | None = None

    def _grab_device(self, dev_path: str, name: str, store: dict[str, int]) -> None:
        if dev_path in store:
            return
        try:
            fd = os.open(dev_path, os.O_RDONLY | os.O_NONBLOCK)
        except PermissionError:
            if not self.perm_warned:
                log(
                    f"Permission denied opening {dev_path} ({name}). "
                    f"Run: sudo {CONFIG_DIR}/scripts/enable-input-lock.sh"
                )
                self.perm_warned = True
            return
        except OSError:
            return

        try:
            fcntl.ioctl(fd, EVIOCGRAB, 1)
            store[dev_path] = fd
            log(f"Grabbed {dev_path} ({name})")
        except OSError as e:
            log(f"EVIOCGRAB failed on {dev_path} ({name}): {e}")
            os.close(fd)

    def _release_store(self, store: dict[str, int], label: str) -> None:
        for dev_path, fd in list(store.items()):
            try:
                fcntl.ioctl(fd, EVIOCGRAB, 0)
            except OSError:
                pass
            try:
                os.close(fd)
            except OSError:
                pass
            del store[dev_path]
        if label:
            log(f"Released {label} grabs")

    def sync_devices(self) -> None:
        pointers, keyboards = discover_physical_devices()
        pointer_paths = {p for p, _ in pointers}
        kbd_paths = {p for p, _ in keyboards}

        for p in list(self.pointer_fds):
            if p not in pointer_paths:
                try:
                    os.close(self.pointer_fds.pop(p))
                except OSError:
                    pass
        for p, name in pointers:
            self._grab_device(p, name, self.pointer_fds)

        for p in list(self.kbd_fds):
            if p not in kbd_paths:
                try:
                    os.close(self.kbd_fds.pop(p))
                except OSError:
                    pass
        for p, name in keyboards:
            self._grab_device(p, name, self.kbd_fds)

    def _display(self, *args: str) -> None:
        """Run niri-display.py in its own unit, so it outlives this process and Sunshine."""
        subprocess.Popen(
            ["systemd-run", "--user", "--no-block", "--collect", "/usr/bin/python3", str(DISPLAY_SCRIPT), *args],
            env=self.env,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )

    def _curtain_pid(self) -> str:
        cmd = ["pgrep", "-n", "-f", f"^(/usr/bin/)?qs -p {CURTAIN_DIR}$"]
        return subprocess.run(cmd, capture_output=True, text=True).stdout.strip()

    def _ipc(self, *args: str) -> bool:
        pid = self._curtain_pid()
        if not pid:
            return False
        try:
            res = subprocess.run(
                ["qs", "ipc", "--pid", pid, "call", "curtain", *args],
                env=self.env,
                capture_output=True,
                timeout=2.0,
            )
            return res.returncode == 0
        except (OSError, subprocess.TimeoutExpired) as e:
            log(f"Curtain IPC failed: {e}")
            return False

    def _curtain(self, status: str) -> None:
        self._ipc("guardPrompt", str(len(self.password)), status, "true" if self.caps else "false")

    def check_curtain(self) -> None:
        """Keep the privacy screen up, and let it say truthfully whether input is blocked."""
        if not self._curtain_pid():
            log("The curtain is gone; starting it again.")
            subprocess.run(["/usr/bin/python3", str(DISPLAY_SCRIPT), "curtain"], env=self.env, capture_output=True)
            self.input_reported = None
        blocked = bool(self.kbd_fds) and not self.perm_warned
        if blocked != self.input_reported and self._ipc("inputState", "true" if blocked else "false"):
            self.input_reported = blocked

    def expire_prompt(self, now: float) -> None:
        if self.prompt_open and self.verify is None and now - self.last_key > 30:
            self.prompt_open = False
            self.password = ""
            self._curtain("closed")

    def on_key(self, code: int) -> str | None:
        """Handle one physical key press. Returns the new prompt status if it changed."""
        ctrl = KEY_LEFTCTRL in self.pressed_keys or KEY_RIGHTCTRL in self.pressed_keys
        alt = KEY_LEFTALT in self.pressed_keys or KEY_RIGHTALT in self.pressed_keys
        self.last_key = time.monotonic()
        if self.verify is not None or self.restore_deadline is not None:
            return None
        if self.prompt_open and code == KEY_CAPSLOCK:
            self.caps = not self.caps
            return "typing"
        if not self.prompt_open:
            if not (code == KEY_U and ctrl and alt):
                return None
            if session_locked():
                # Nobody is logged in remotely: hand the lock screen back to the console, like RDP.
                log("Ctrl+Alt+U while locked -> returning the lock screen to the console.")
                self._display("disconnect")
                return None
            log("Ctrl+Alt+U -> asking for the root password.")
            self.prompt_open = True
            self.password = ""
            self.caps = caps_led()
            return "typing"
        if code == KEY_ESC:
            self.prompt_open = False
            self.password = ""
            return "closed"
        if code == KEY_BACKSPACE:
            self.password = self.password[:-1]
            return "typing"
        if code in KEY_ENTER:
            if not self.password:
                return None
            self.verify = subprocess.Popen(
                ["/usr/bin/python3", str(DISPLAY_SCRIPT), "verify-root-disconnect"],
                env=self.env,
                stdin=subprocess.PIPE,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
            self.verify.stdin.write((self.password + "\n").encode("utf-8"))
            self.verify.stdin.close()
            return "verifying"
        if code in KEYMAP and not ctrl and not alt:
            plain, shifted = KEYMAP[code]
            shift = any(k in self.pressed_keys for k in KEY_SHIFT)
            if plain.isalpha() and self.caps:
                shift = not shift
            self.password += shifted if shift else plain
            return "typing"
        return None

    def check_verify(self) -> None:
        if self.verify is None or self.verify.poll() is None:
            return
        failed = self.verify.returncode != 0
        self.verify = None
        self.password = ""
        if failed:
            self._curtain("wrong")

    def sync_workspaces(self) -> None:
        if session_locked():
            self.workspaces_synced = False
        elif not self.workspaces_synced:
            res = subprocess.run(
                ["/usr/bin/python3", str(DISPLAY_SCRIPT), "sync-workspaces"], env=self.env, capture_output=True
            )
            self.workspaces_synced = res.returncode == 0

    def _drain_fd(self, fd: int, is_kbd: bool) -> str | None:
        status = None
        while True:
            try:
                data = os.read(fd, EVENT_STRUCT.size * 32)
            except BlockingIOError:
                break
            except OSError:
                break
            if not data:
                break
            if not is_kbd:
                continue
            for offset in range(0, len(data) - (len(data) % EVENT_STRUCT.size), EVENT_STRUCT.size):
                _, _, ev_type, code, value = EVENT_STRUCT.unpack_from(data, offset)
                if ev_type != EV_KEY:
                    continue
                if value == 1:
                    self.pressed_keys.add(code)
                    status = self.on_key(code) or status
                elif value == 0:
                    self.pressed_keys.discard(code)
        return status

    def run(self) -> int:
        log(f"InputGuard starting pid={os.getpid()}")

        def handle_stop(_signum, _frame):
            self.running = False

        signal.signal(signal.SIGTERM, handle_stop)
        signal.signal(signal.SIGINT, handle_stop)

        last_scan = last_sync = 0.0
        try:
            while self.running:
                now = time.monotonic()
                if self.restore_deadline is None:
                    event = self.watcher.poll()
                    if event is not None:
                        log(f"Sunshine event '{event}' -> restoring the console.")
                        # Closing Moonlight without "Quit App" leaves a paused session behind.
                        self._display("restore", *(["--close-paused"] if event == "disconnected" else []))
                        self.restore_deadline = now + 40
                    elif now - last_sync >= 0.7:
                        self.sync_workspaces()
                        last_sync = now
                elif now > self.restore_deadline:
                    log("restore did not stop this process in time; releasing the devices.")
                    break
                self.check_verify()
                self.expire_prompt(now)

                if now - last_scan >= 2.0:
                    self.sync_devices()
                    if self.restore_deadline is None:
                        self.check_curtain()
                    last_scan = now

                all_fds = list(self.pointer_fds.values()) + list(self.kbd_fds.values())
                if not all_fds:
                    time.sleep(0.2)
                    continue
                try:
                    readable, _, _ = select.select(all_fds, [], [], 0.2)
                except (InterruptedError, ValueError, OSError):
                    continue

                kbd_fd_set = set(self.kbd_fds.values())
                status = None
                for fd in readable:
                    status = self._drain_fd(fd, fd in kbd_fd_set) or status
                if status:
                    self._curtain(status)
        finally:
            self._release_store(self.pointer_fds, "physical pointers")
            self._release_store(self.kbd_fds, "physical keyboards")
            log("InputGuard stopped cleanly.")
        return 0


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--log-offset", type=int, default=None)
    parser.add_argument("--log-inode", type=int, default=None)
    args = parser.parse_args()
    return InputGuard(args.log_offset, args.log_inode).run()


if __name__ == "__main__":
    sys.exit(main())
