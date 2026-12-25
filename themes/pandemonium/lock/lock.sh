#!/bin/sh
# Pandemonium lock screen. DMS's customPowerActionLock points at this script.
#   lock.sh          lock and return at once
#   lock.sh --wait   return once the compositor confirms the lock; can be followed by `&& systemctl suspend`
# If the lock screen misbehaves, log in on a TTY and run:
#   qs ipc -p ~/.config/quickshell/archkit-lock --any-display call lock unlock
dir=$(dirname "$(readlink -f "$0")")
run="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/archkit-lock"

if [ "$1" = "--supervise" ]; then
    exec 9>"$run.flock"
    until flock -n 9; do
        [ -e "$run.released" ] || exit 0 # already locked
        sleep 0.1                        # the previous one is still playing its unlock animation
    done
    rm -f "$run.secure" "$run.released" "$run.refused"
    tries=0
    # If the locker crashes the session stays locked; it has to be started again to accept a password
    while [ "$tries" -lt 4 ]; do
        env -u QS_CONFIG_PATH -u QS_CONFIG_NAME QT_QPA_PLATFORM=wayland qs -p "$dir" 9>&- >/dev/null 2>&1
        if [ -e "$run.released" ]; then
            rm -f "$run.secure" # released is cleared by the next lock; a queued lock relies on it
            # This tells DMS that the custom locker is done; without it the next loginctl lock-session has no effect
            loginctl unlock-session >/dev/null 2>&1
            exit 0
        fi
        [ -e "$run.refused" ] && exit 1
        tries=$((tries + 1))
        sleep 0.3
    done
    # Keeps failing: fall back to DMS's own lock screen
    dms ipc call settings set customPowerActionLock ""
    dms ipc call lock lock
    sleep 1
    dms ipc call settings set customPowerActionLock "'$dir/lock.sh'"
    exit 1
fi

# When not locked, clear a marker that may be left from last time
flock -n "$run.flock" rm -f "$run.secure"
setsid -f "$0" --supervise >/dev/null 2>&1 </dev/null
[ "$1" = "--wait" ] || exit 0

i=0
while [ ! -e "$run.secure" ]; do
    i=$((i + 1))
    [ "$i" -gt 80 ] && exit 1
    sleep 0.1
done
