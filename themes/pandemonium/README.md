# 万魔殿 Pandemonium

给 niri + DankMaterialShell（DMS）用的二次元桌面主题，一键应用，一键还原。

这是《酒鬼女神的酒诡》（PUKEY GODDESS SHOT TRICK）的同人作品，与官方无关。

一间地狱酒吧，加上 P5R 式的斜切色块和错位硬投影。

- **梵·醺儿**：桌面右下角的表情卡片，状态栏也有头像。系统越忙她越醉，凌晨会睡着，14 天没更新会生气；点她会说话
- **锁屏**：密码是一排酒杯，输错会打翻，解锁时斜条切开画面
- **壁纸**：游戏官方主视觉，3840×2160
- **酒杯工作区**：当前满杯，有窗口半杯，空的是空杯；点击切换，滚轮换杯
- **记分板和性能页**：状态栏上 CPU 对 RAM，两侧是液柱，到 85% 变红。左键打开斜切性能页，右键打开 DMS 原来的进程列表
- **灵动岛**：收起状态、通知和音量亮度提示都是斜切的。左键打开时钟、天气和音乐，右键打开 DMS 原来的面板
- **控制面板**：整块斜切，开着的项目是白色斜条。左键打开，右键打开 DMS 原来的控制中心，在按钮上滚轮调音量
- **配色**：不改你的设置。开着 DMS 自动取色时，窗口边框、终端等颜色跟着壁纸走；酒杯、记分板和斜切面板用自己的固定颜色

## 使用

在这个文件夹里运行：

```sh
./theme apply      # 备份后应用，重复执行等于更新
./theme restore    # 还原
./theme status     # 查看状态
```

需要 DMS 2.2 以上、niri、Quickshell、Python 3、matugen 和 ImageMagick。第一次 `apply` 会从发行商官网下载约 11 MB 图片，之后用缓存。字体用到 C059（`gsfonts`）和思源黑体，没有时会换成系统默认字体。

想看她的各种表情：

```sh
dms ipc call pandemonium mood drunk   # sober tipsy drunk sleep sulk，auto 恢复自动
```

用快捷键打开面板，可以在 niri 里绑定这些命令：

```sh
dms ipc call pandemonium-panel toggle     # 控制面板
dms ipc call pandemonium-monitor toggle   # 性能页
dms ipc call pandemonium-island toggle    # 灵动岛
```

预览锁屏，不会真的上锁：

```sh
qs -p ~/.config/quickshell/archkit-lock/demo.qml
```

锁屏万一出问题，可以切到 TTY 登录后解锁：

```sh
qs ipc -p ~/.config/quickshell/archkit-lock --any-display call lock unlock
```

## 会改动什么

| 位置 | 改动 |
|---|---|
| `~/.config/dms/settings.json` | 锁屏命令、桌面组件；状态栏里的工作区、CPU / 内存、控制中心按钮换成插件，并加上她的头像 |
| `~/.config/dms/plugins/` | 新增 `pandemoniumShots`、`pandemoniumBoard`、`pandemoniumKeeper`、`pandemoniumControl`、`pandemoniumIsland`，文件夹名后面带一段内容摘要 |
| `~/.config/dms/archkit/` | 新增壁纸 |
| `~/.local/state/dms/session.json` | 壁纸路径、表情卡片的位置 |
| `~/.config/quickshell/archkit-lock/` | 新增锁屏 |
| `~/.cache/arch-kit/` | 下载的官方图和裁好的图，`restore` 不删，可以手动删 |
| `~/.config/niri/config.kdl` | 末尾加一行带 `// arch-kit` 标记的 include |
| `~/.config/niri/archkit/` | 不改窗口外观；如果有「锁屏并挂起」的快捷键，会加一条等锁好再挂起的覆盖版 |

换壁纸后，DMS 会照常重新生成各应用的颜色文件，并运行你自己的 matugen 模板。

`restore` 只撤销上面这些，应用之后你改过的其他设置会保留。每次操作前的备份在 `~/.local/state/arch-kit/backups/`。

## 目录

```
theme                         安装脚本
art/                          自备的图片放这里，不进仓库
plugins/pandemoniumShots/     酒杯工作区
plugins/pandemoniumBoard/     记分板和性能页
plugins/pandemoniumKeeper/    表情卡片和头像
plugins/pandemoniumControl/   控制面板，以及几块斜切面板共用的组件
plugins/pandemoniumIsland/    灵动岛
lock/                         锁屏
```

## 换成自己的图

把图片放进这里的 `art/`（没有就新建），再执行一次 `apply`。只放想换的就行，文件名和格式要一致：

- `wallpaper.jpg`：壁纸，锁屏也用它
- `femme-sober.png`、`femme-tipsy.png`、`femme-drunk.png`、`femme-sleep.png`、`femme-sulk.png`：五种表情，宽高比约 1.1:1

这个文件夹已经写进 `.gitignore`，不会被提交。

## 素材来源

壁纸和表情图 ©Alliance Arts Inc.，角色设计 odyk，来自官方的[二创与直播指南](https://alliance-arts.co.jp/en/news-detail/2794/)页面。

官方禁止再次分发这些素材，所以仓库里没有图片，由脚本下载到你自己的电脑上。请只在个人桌面上使用，不要把下载的图打包转发。

仓库的 MIT 许可证只管代码，不包括这些官方图片。

酒杯、记分板、斜条等界面图形由代码绘制，版式参考了《女神异闻录 5 皇家版》。
