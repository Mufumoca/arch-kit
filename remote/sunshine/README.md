# Sunshine 远程桌面

用 Moonlight 远程使用 niri 桌面，连接、锁屏和断开的行为参照 Windows 远程桌面。

- **连入**：打开一块虚拟显示器，分辨率跟随客户端，所有工作区搬过去，看到的就是本机正在用的桌面
- **本机屏幕**：远程期间显示「这台电脑正在被远程使用」，不露出桌面内容，本机键盘和鼠标停用
- **锁着也能连**：在远端看到的是真正的锁屏，输密码解锁后工作区再搬过去
- **断开**：工作区搬回来，先锁屏，确认锁上了才撤掉遮挡画面、恢复键鼠。没锁上的话遮挡画面会一直留着
- **在本机收回**：按 Ctrl+Alt+U，输入 root 密码，断开远程并回到桌面；如果当时是锁屏状态，直接回到本机锁屏
- **开机就能连**（可选）：自动登录后立即锁屏，Sunshine 随之上线

## 使用

在这个文件夹里运行：

```sh
./remote apply      # 备份后安装，重复执行等于更新
./remote status     # 查看状态，以及还差哪些需要 root 的步骤
./remote restore    # 还原
```

虚拟显示器要占用一个**没有插线**的接口，默认 HDMI-A-1。接口名可以用 `niri msg outputs` 查看，不一样时自己指定：

```sh
./remote apply --virtual HDMI-A-2 --physical DP-1
```

然后运行需要 root 的步骤，`apply` 会列出还没做的：

```sh
sudo ~/.config/sunshine/scripts/enable-virtual-display.sh HDMI-A-1   # 虚拟显示器，之后要重启
sudo ~/.config/sunshine/scripts/enable-input-lock.sh                 # 允许停用本机键鼠
sudo ~/.config/sunshine/scripts/enable-boot-autologin.sh             # 可选：开机自动登录并锁屏
```

最后启用 Sunshine，在本机打开 <https://127.0.0.1:47990> 设置账号并配对：

```sh
systemctl --user enable sunshine
systemctl --user restart sunshine
```

想看遮挡画面的样子，按 Esc 关闭：

```sh
python3 ~/.config/sunshine/scripts/niri-display.py preview
```

## 需要什么

- niri、Sunshine、Quickshell、Python 3，x86_64
- 能用命令锁屏：优先用 DankMaterialShell 里设置的锁屏命令，其次是 DMS 自带锁屏，最后是 `loginctl lock-session`
- 虚拟显示器的脚本只支持 mkinitcpio + GRUB；自动登录的脚本只支持 greetd
- root 账号要设过密码，否则 Ctrl+Alt+U 没法验证。密码按美式键盘布局读取

字体用到思源黑体，没有时会换成系统默认字体。

目前只在一台电脑上用过（niri 26.04、Sunshine 2026.914）。连接、断开和锁着时连入都实际跑过；开机自动登录后的锁屏还没有重启验证，第一次重启时请在电脑旁看着。

## 在 Mac 上用 Cmd 当 Super

在 Moonlight 设置里打开 “Capture system keyboard shortcuts”。不打开的话，Cmd 不会传到这边。

## 会改动什么

| 位置 | 改动 |
|---|---|
| `~/.config/sunshine/sunshine.conf` | 采集方式和采集的显示器会改成这里的；你自己的 `global_prep_cmd` 保留，再追加一条；其余几项没设过才写 |
| `~/.config/sunshine/` | 新增 `scripts/`、`curtain/`、`edid/`、`outputs.json` |
| `~/.config/systemd/user/app-dev.lizardbyte.app.Sunshine.service.d/` | 新增 `restore-display.conf`：Sunshine 停止或崩溃时也会锁屏并恢复本机 |
| `~/.config/niri/sunshine-virtual.kdl` | 新增，平时关闭虚拟显示器 |
| `~/.config/niri/config.kdl` | 末尾加一行 include，已经有就不加 |
| `/etc/default/grub`、`/etc/mkinitcpio.conf`、`/usr/lib/firmware/edid/` | `enable-virtual-display.sh` 加内核参数和 EDID |
| `/etc/udev/rules.d/61-sunshine-input-guard.rules` | `enable-input-lock.sh` 新增 |
| `/etc/greetd/config.toml` | `enable-boot-autologin.sh` 加 `[initial_session]` |

`restore` 撤销用户目录里的改动；`/etc` 里的用对应的 `disable-*.sh` 撤销。每次操作前的备份在 `~/.local/state/arch-kit/backups/`。

Sunshine 的账号、证书和配对记录也在 `~/.config/sunshine/` 里，脚本不会读取或备份它们。不要把那个文件夹整个提交到仓库。

## 出问题时

日志在 `~/.config/sunshine/`：`niri-display.log`（显示器、工作区、锁屏）、`input-guard.log`（键鼠）、`curtain.log`（遮挡画面）。

本机画面卡在遮挡状态时，切到 TTY 登录后运行下面的命令，它会锁屏并恢复本机：

```sh
python3 ~/.config/sunshine/scripts/niri-display.py restore
```

## 目录

```
remote                        安装脚本
sunshine.conf                 Sunshine 配置模板
scripts/niri-display.py       连接、断开、锁屏和工作区
scripts/input-guard.py        停用本机键鼠，读取 Ctrl+Alt+U
scripts/enable-*、disable-*   需要 root 的步骤和对应的撤销
curtain/                      遮挡画面
edid/                         虚拟显示器的 EDID
niri/、systemd/               对应的配置片段
```
