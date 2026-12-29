# Shai_linux

My [niri](https://github.com/YaLTeR/niri) and Umbriel desktops with the [Noctalia](https://noctalia.dev) shell, plus Alacritty, fish and fastfetch configs.

Works on CachyOS and Arch.

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/Shaiyon69/Shai_linux/main/install.sh | bash
```

It asks which desktop you want (niri, Umbriel or both) and whether to install my apps too. To choose without being asked, add `-s -- --desktop both --apps` after `bash`.

To see what it would change first:

```sh
curl -fsSL https://raw.githubusercontent.com/Shaiyon69/Shai_linux/main/install.sh | bash -s -- --dry-run
```

Then log out and choose niri or Umbriel on your login screen.

## What it does

1. Installs the packages in `packages.txt`, plus `packages-niri.txt` and/or `packages-umbriel.txt`. My apps, in `packages-apps.txt`, are optional.
2. Validates the configs, and stops without changing anything if they fail.
3. Backs up each file it replaces to `~/.local/state/shai_linux/backups/<timestamp>/`.
4. Copies the configs into place, and marks Noctalia's first-run wizard as done.
5. Installs the login screen theme, if your system uses SDDM.
6. Speeds up the Adwaita for Steam theme, if it's installed.

It's safe to run again, which is also how you update.

## Good to know

- **Replaced files:** your niri and/or Umbriel (only what you chose), Noctalia, Alacritty, fastfetch, MangoHud, AdwSteamGtk `custom.css`, `config.fish` and `fish_prompt.fish` configs are replaced, and Noctalia's `settings.toml` too.
- **Discord overlay:** `discover_overlay/config.ini` styles [Discover Overlay](https://github.com/trigg/Discover), which is only installed with `--apps`. Replacing that file logs it out of Discord, so authorize it again on next start. `Mod+N` shows or hides names.
- **Monitor settings:** an existing `~/.config/niri/cfg/display.kdl` is kept. Otherwise edit that file for your monitor, using `niri msg outputs`. For Umbriel, put `[output.*]` blocks in `~/.config/umbriel/display.toml`, which the installer never touches; `umbriel outputs` lists your monitors. Anything in `umbriel/config.toml` itself is replaced.
- **Gaming:** FreeSync is off. To use it only while a Steam game window (`steam_app_*`) is on screen, add `variable-refresh-rate on-demand=true` to your monitor in `display.kdl`. MangoHud loads in every Vulkan game, hidden; `Mod+F12` shows it. Restart Steam after install so games pick up `MANGOHUD=1`.
- **App theming:** Noctalia's user templates (`noctalia/templates/`) also write `~/.config/shaiyon-theme/chimaera.css` and `messapp.css`. Chimaera's "Noctalia" theme preset and Messapp's "Noctalia" palette pick them up live. GTK, Qt (qt6ct) and Alacritty apps follow through Noctalia's built-in templates; GTK4 apps read colors only at startup, so a hook reopens LACT's window if it is open (unapplied LACT edits are lost).
- **Steam theme:** if [Adwaita for Steam](https://github.com/tkashkin/Adwaita-for-Steam) is installed (for example with the AUR package `adwsteamgtk`), the installer rewrites it without CSS nesting, which makes Steam's UI about 5x faster to restyle. `AdwSteamGtk/custom.css` also turns off its hover animations. Noctalia renders it from `noctalia/templates/steam-custom.css` on every theme change, so Steam's surfaces and accent follow the desktop theme (Play/Install buttons and friends in game stay gold); after each change, `noctalia/templates/steam-apply.sh` runs `adwaita-steam-gtk -i` to install it and then re-runs the speed-up, so only a Steam restart is left. Keep "Install custom CSS" on in AdwSteamGtk. A manual AdwSteamGtk update also undoes the speed-up: run `node ~/.local/share/steam-adwaita-flatten/flatten.js` again, then restart Steam. The originals are kept as `.orig` files in `~/.local/share/Steam/steamui/adwaita/`.
- **Cursor and icons:** the configs use `Kitty-Cursor` at size 32, a Windows cursor by [NOiiRE](https://noiire.carrd.co) that I converted with `win2xcur`. All rights are reserved by its author, so it isn't included here. For a free alternative, extract `Bibata-Modern-Ice.tar.xz` from [Bibata's releases](https://github.com/ful1e5/Bibata_Cursor) into `~/.local/share/icons/` and set `Bibata-Modern-Ice` in `configs/niri/cfg/misc.kdl` and `configs/umbriel/config.toml`. Icons are Papirus-Dark; GTK apps need `gsettings set org.gnome.desktop.interface icon-theme Papirus-Dark` and `gsettings set org.gnome.desktop.interface cursor-theme <name>`.
- **Default shell:** this isn't changed. To use fish, run `chsh -s /usr/bin/fish`.
- **Login screen:** other login managers are left alone. To undo the theme, run `sudo rm /etc/sddm.conf.d/zz-shai_linux.conf`.
- **Tailscale:** the Tailscale plugin puts an icon in the bar (dimmed when off) with peers, exit nodes and toggles in its panel. First run `sudo tailscale up --operator=$USER`.
- **Plugins:** Noctalia installs the plugins listed in `templates/noctalia-settings.toml` on first start. Several need extra packages, which `--apps` adds except for `bitwarden-cli` and `cups`: `scrcpy`, `slurp`, `hyprpicker`, `tesseract`, `tesseract-data-eng`, `translate-shell`, `yt-dlp`, `bitwarden-cli`, `cups`, `python-wand`, `wf-recorder`, plus AUR `win2xcur`. LocalSend Plus builds its helper with `cargo` from its panel. Local copies in `noctalia/plugins-local/` (Gamer Mode, Discord Voice, Tailscale, LocalSend Plus, Media Downloader) plus `shortcuts` (control center tiles: Wallpaper opens a narrow picker for images directly in `~/Pictures`; Tools opens Gamer Mode, LocalSend, Tailscale, Downloads and Proton Pass (opens the `proton-pass` desktop app); plus Wi-Fi, Bluetooth and volume bar icons in the same Tabler outline style as home and the launcher) restyle panels or open them centered on the bar; they no longer get upstream updates.
- **Apps:** with `--apps`, anything the repos don't have comes from the AUR through `paru` or `yay`, which shows you each build script first (`--yes` skips that review). Chimaera is downloaded from its [releases page](https://github.com/Shaiyon69/Skibidevs/releases). An app that fails to install is listed at the end and doesn't stop the rest. The list is made for CachyOS; on plain Arch, enable `multilib` for Steam, and a few names may not exist. Afterwards, sign in to your apps, install the Craft apps from the ArtCraft launcher, add Vencord to Discord, and run `sudo systemctl enable --now tailscaled` for Tailscale.
- **Clip that:** `Mod+Shift+G` needs a manual setup: copy the files in `configs/niri/clip-that/` into place (see the script) and install `whisper.cpp` and `gpu-screen-recorder`.
- **Not installed:** `configs/niri-goldengate/` (a patched niri) and `configs/sunshine/` are my own setups, kept here for reference.
- **Laptops:** the bar has no battery or brightness widgets. Add `"battery"` and `"brightness"` to `end` in `~/.config/noctalia/config.toml`.

## Options

| Option | What it does |
|---|---|
| `--desktop niri\|umbriel\|both` | Picks the desktop without asking. With `--yes` and no choice, installs niri |
| `--apps` | Also installs my apps, without asking. With `--yes` alone, they're skipped |
| `--dry-run` | Shows what would change, without changing anything |
| `--yes` | Doesn't ask for confirmation |
| `--no-packages` | Only installs config files |
| `--no-reload` | Doesn't reload the running desktop |
| `--no-login-theme` | Doesn't install the login screen theme |
| `--only-login-theme` | Only installs the login screen theme |
