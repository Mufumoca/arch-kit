#!/bin/sh
# 万魔殿锁屏。DMS 的 customPowerActionLock 指向本脚本。
#   lock.sh          上锁，立即返回
#   lock.sh --wait   等合成器确认上锁再返回，可接 `&& systemctl suspend`
# 锁屏出意外时，可切到 TTY 登录后执行：
#   qs ipc -p ~/.config/quickshell/archkit-lock --any-display call lock unlock
dir=$(dirname "$(readlink -f "$0")")
run="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/archkit-lock"

if [ "$1" = "--supervise" ]; then
    exec 9>"$run.flock"
    until flock -n 9; do
        [ -e "$run.released" ] || exit 0 # 已经锁着
        sleep 0.1                        # 上一次正在播解锁动画，等它退出再锁
    done
    rm -f "$run.secure" "$run.released" "$run.refused"
    tries=0
    # 锁屏进程异常退出时会话仍是锁住的，重新拉起来才能输密码
    while [ "$tries" -lt 4 ]; do
        env -u QS_CONFIG_PATH -u QS_CONFIG_NAME QT_QPA_PLATFORM=wayland qs -p "$dir" 9>&- >/dev/null 2>&1
        if [ -e "$run.released" ]; then
            rm -f "$run.secure" # released 留给下次上锁时清，排队中的上锁要靠它判断
            # DMS 靠这个信号知道自定义锁屏已结束，否则下次 loginctl lock-session 不生效
            loginctl unlock-session >/dev/null 2>&1
            exit 0
        fi
        [ -e "$run.refused" ] && exit 1
        tries=$((tries + 1))
        sleep 0.3
    done
    # 反复失败：退回 DMS 自带锁屏
    dms ipc call settings set customPowerActionLock ""
    dms ipc call lock lock
    sleep 1
    dms ipc call settings set customPowerActionLock "'$dir/lock.sh'"
    exit 1
fi

# 没有锁着时，清掉上次可能残留的标记
flock -n "$run.flock" rm -f "$run.secure"
setsid -f "$0" --supervise >/dev/null 2>&1 </dev/null
[ "$1" = "--wait" ] || exit 0

i=0
while [ ! -e "$run.secure" ]; do
    i=$((i + 1))
    [ "$i" -gt 80 ] && exit 1
    sleep 0.1
done
