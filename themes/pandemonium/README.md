# Pandemonium

An anime-style desktop theme for niri + DankMaterialShell (DMS). One command to apply, one to restore.

This is a fan work of *Drunken Goddess Reflux* (Japanese title: *PUKEY GODDESS SHOT TRICK*) and is not affiliated with the publisher.

A bar in hell, with P5R-style slanted colour blocks and hard offset shadows. The text shown on the desktop is in Chinese.

- **Femme Soule**: a mood card in the bottom right corner of the desktop, plus an avatar in the bar. The busier the system, the drunker she gets; she falls asleep late at night and sulks after 14 days without updates. Click her and she talks
- **Lock screen**: the password is a row of glasses. A wrong one knocks them over, and unlocking slices the screen open
- **Wallpaper**: the game's official key visual, 3840×2160
- **Workspace glasses**: full for the current workspace, half full if it has windows, empty if not. Click to switch, scroll to change glasses
- **Scoreboard and performance page**: CPU versus RAM in the bar, with a column of liquid on each side that turns red at 85%. Left click opens the slanted performance page, right click opens DMS's own process list
- **Launcher**: a wine list. Results on the left, a bottle label with icon, description and extra actions on the right. Search, ranking, files and plugins come from DMS itself. Left click on the bar button opens it, right click opens DMS's own launcher
- **Fullscreen launcher**: the same search as a hand of cards on the game's table, with torn panels and brush strokes. The more often you open an app, the more roses its card lights up. Windows the app already has open are listed on the left; click one to jump there. This is the default; F11 switches between the two views, and the last one used is remembered
- **Dock**: takes the place of DMS's dock if you use one at the bottom of the screen. A white slab slides to the app in use, icons push their neighbours aside under the pointer, and every open window is a dash. It hides until the pointer touches the edge. Pins, folders, menus, icon size, grouping and hiding follow the DMS dock settings; switch DMS's own dock on again there and this one steps back
- **Dynamic island**: the collapsed state, notifications and volume/brightness popups are all slanted. Left click opens clock, weather and music, right click opens DMS's own panel
- **Control panel**: slanted as a whole, with active items as white slashes. Left click opens it, right click opens DMS's own control center, and scrolling on the button changes the volume
- **Colours**: your settings are left alone. With DMS's automatic colours on, window borders, terminal and so on follow the wallpaper; the glasses, scoreboard and slanted panels use their own fixed colours

## Usage

Run in this folder:

```sh
./theme apply      # back up, then apply; run it again to update
./theme restore    # restore
./theme status     # show the current state
```

Requires DMS 2.2 or later, niri, Quickshell, Python 3, matugen and ImageMagick. The first `apply` downloads about 11 MB of images from the publisher's website; after that they come from the cache. The fonts are C059 (`gsfonts`), Source Han Sans and Noto Serif CJK, with the system default as a fallback.

To see her different moods:

```sh
dms ipc call pandemonium mood drunk   # sober tipsy drunk sleep sulk; auto goes back to automatic
```

To open the panels with shortcuts, bind these commands in niri:

```sh
dms ipc call pandemonium-panel toggle     # control panel
dms ipc call pandemonium-monitor toggle   # performance page
dms ipc call pandemonium-island toggle    # dynamic island
dms ipc call pandemonium-dock peek        # show the hidden dock for a moment
dms ipc call pandemonium-launcher toggle  # launcher
dms ipc call pandemonium-launcher view window   # small launcher from now on; full goes back, toggle switches
```

Binds that already open DMS's launcher are redirected to the new one by `apply`. Keys inside the launcher:

| Key | Action |
|---|---|
| Left / Right or the wheel, Enter | fullscreen: select, open |
| Up / Down | fullscreen: pick an action from the menu on the right; small launcher: select |
| Tab | pick an action in either view |
| F1 – F9 | open one of the first nine results |
| F11 | switch between the small and the fullscreen launcher |
| Ctrl + Tab, Ctrl + 1 – 4 | switch category: all, apps, files, plugins |
| Esc | close |

To preview the lock screen without really locking:

```sh
qs -p ~/.config/quickshell/archkit-lock/demo.qml
```

If the lock screen ever misbehaves, log in on a TTY and unlock with:

```sh
qs ipc -p ~/.config/quickshell/archkit-lock --any-display call lock unlock
```

## What it changes

| Location | Change |
|---|---|
| `~/.config/dms/settings.json` | Lock command and desktop widgets; the launcher, workspace, CPU / memory and control center widgets in the bar are replaced by plugins, and her avatar is added; an enabled dock gets auto-hide, magnification and wider icon spacing, and is switched off if it is at the bottom, where the theme's dock replaces it |
| `~/.config/dms/plugins/` | Adds `pandemoniumShots`, `pandemoniumBoard`, `pandemoniumKeeper`, `pandemoniumControl`, `pandemoniumIsland`, `pandemoniumLauncher` and `pandemoniumDock`, each folder name followed by a content hash |
| `~/.config/dms/archkit/` | Adds the wallpaper |
| `~/.local/state/dms/session.json` | Wallpaper path and the position of the mood card |
| `~/.config/quickshell/archkit-lock/` | Adds the lock screen |
| `~/.cache/arch-kit/` | Downloaded official images and the crops made from them; `restore` keeps them, delete them by hand if you like |
| `~/.config/niri/config.kdl` | Adds one include line marked `// arch-kit` at the end |
| `~/.config/niri/archkit/` | Window looks are left alone; if you have a "lock and suspend" bind, an override is added that suspends only once locked; binds that open the DMS launcher get an override that opens the new one |

After a wallpaper change DMS regenerates the colour files of your apps as usual and runs your own matugen templates.

`restore` only undoes the changes above; other settings you changed after applying are kept. A backup from before each run is in `~/.local/state/arch-kit/backups/`.

## Layout

```
theme                         installer
art/                          your own images go here, not part of the repo
plugins/pandemoniumShots/     workspace glasses
plugins/pandemoniumBoard/     scoreboard and performance page
plugins/pandemoniumKeeper/    mood card and avatar
plugins/pandemoniumControl/   control panel, and parts shared by the slanted panels
plugins/pandemoniumIsland/    dynamic island
plugins/pandemoniumLauncher/  launcher
plugins/pandemoniumDock/      dock
lock/                         lock screen
```

## Using your own images

Put images into `art/` here (create it if needed) and run `apply` again. Only add the ones you want to replace; names and formats must match:

- `wallpaper.jpg`: the wallpaper, also used by the lock screen and the fullscreen launcher
- `femme-sober.png`, `femme-tipsy.png`, `femme-drunk.png`, `femme-sleep.png`, `femme-sulk.png`: the five moods, aspect ratio about 1.1:1

The folder is in `.gitignore` and will not be committed.

## Asset sources

Wallpaper and mood images ©Alliance Arts Inc., character design by odyk, from the official [Fan Content & Streaming Guidelines](https://alliance-arts.co.jp/en/news-detail/2794/) page.

The publisher forbids redistributing these assets, so the repo contains no images; the script downloads them to your own computer. Please use them on your personal desktop only and do not repackage or share the downloaded images.

The repo's MIT license covers the code only, not these official images.

The glasses, scoreboard, slashes, cards and other interface graphics are drawn in code, with a layout inspired by *Persona 5 Royal* and the game itself.
