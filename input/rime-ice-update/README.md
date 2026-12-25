# rime-ice-update

Keeps the Chinese dictionaries of [rime-ice](https://github.com/iDvel/rime-ice) up to date, without root and without waiting for a package update.

rime-ice is a set of local files and does not update itself. This script fetches the newest dictionaries, compiles them in a scratch folder first, and only puts them in place if that works. A running fcitx5 is then asked to reload Rime.

## Usage

```sh
./rime-ice-update install   # update now, then every week with a systemd user timer
./rime-ice-update run       # update once
./rime-ice-update status    # show what is in use
./rime-ice-update remove    # stop the timer and go back to the packaged dictionaries
```

Requires fcitx5-rime, the package `rime-ice-git` (the schema still comes from there), `rime_deployer` (part of `librime`), git and Python 3. A missed run is made up for after the next start.

The timer runs the script from this folder, so run `install` again after moving it.

## What it changes

| Location | Change |
|---|---|
| `~/.local/share/fcitx5/rime/rime_ice.dict.yaml`, `cn_dicts/` | The dictionaries. Rime prefers them over the packaged ones |
| `~/.config/systemd/user/rime-ice-update.*` | The weekly timer |
| `~/.cache/arch-kit/rime-ice/` | A shallow clone with only the dictionaries checked out |
| `~/.local/state/arch-kit/rime-ice.json` | Checksums of the files it wrote |

Your own settings (`*.custom.yaml`) and learned words are never touched. If one of the dictionary files is your own or was edited by hand, the script stops instead of overwriting it.

The dictionaries belong to the rime-ice project (GPL-3.0) and are only downloaded, not part of this repo.
