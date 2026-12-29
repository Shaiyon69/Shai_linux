#!/usr/bin/env bash
#
# Shai_linux installer: niri and/or Umbriel with Noctalia, Alacritty, fish and fastfetch configs.
#
#   curl -fsSL https://raw.githubusercontent.com/Shaiyon69/Shai_linux/main/install.sh | bash
#
# To pass options through curl:  ... | bash -s -- --dry-run
#
# Everything lives in functions and main runs on the last line, so a download
# cut off halfway does nothing instead of running half a script.

set -euo pipefail

REPO_URL="${SHAI_LINUX_REPO_URL:-https://github.com/Shaiyon69/Shai_linux.git}"

CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}"
DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}"
BACKUP_DIR="$STATE_DIR/shai_linux/backups/$(date +%Y%m%d-%H%M%S)"

DRY_RUN=0
ASSUME_YES=0
INSTALL_PACKAGES=1
RELOAD=1
LOGIN_THEME=1
ONLY_LOGIN_THEME=0
DESKTOP=""
APPS=""

CHIMAERA_RELEASES="https://api.github.com/repos/Shaiyon69/Skibidevs/releases?per_page=100"
CHIMAERA_APP="$HOME/Applications/chimaera.appimage"

# Named to load last in sddm.conf.d, so it beats files such as kde_settings.conf.
LOGIN_THEME_DIR="/usr/share/sddm/themes/shai_linux"
LOGIN_THEME_CONF="/etc/sddm.conf.d/zz-shai_linux.conf"
# Names from before the repo was renamed. The old .conf sorts later, so it would win if left behind.
OLD_LOGIN_THEME_DIR="/usr/share/sddm/themes/shai_niri"
OLD_LOGIN_THEME_CONF="/etc/sddm.conf.d/zz-shai_niri.conf"

WORK_DIR=""
SOURCE_DIR=""
STAGE_DIR=""
MISSING_PACKAGES=()
REPO_APPS=()
AUR_APPS=()

info() { printf '\033[1;34m::\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$*" >&2; }
die() {
    printf '\033[1;31merror:\033[0m %s\n' "$*" >&2
    exit 1
}

usage() {
    cat <<'EOF'
Usage: install.sh [options]

  --desktop NAME  Install niri, umbriel or both (asks if not given; niri with --yes)
  --apps          Also install my apps, listed in packages-apps.txt (asks if not given; no with --yes)
  --dry-run       Show what would change, without changing anything
  --yes           Don't ask for confirmation
  --no-packages   Only install config files, skip pacman
  --no-reload     Don't reload the running desktop
  --no-login-theme      Don't install the SDDM login screen theme
  --only-login-theme    Only install the SDDM login screen theme
  -h, --help      Show this help

Files that get replaced are backed up first, to
~/.local/state/shai_linux/backups/<timestamp>/
EOF
}

parse_args() {
    while [ $# -gt 0 ]; do
        case "$1" in
            --desktop)
                DESKTOP="${2:-}"
                case "$DESKTOP" in
                    niri | umbriel | both) ;;
                    *) die "--desktop needs niri, umbriel or both" ;;
                esac
                shift
                ;;
            --apps) APPS=1 ;;
            --dry-run) DRY_RUN=1 ;;
            --yes) ASSUME_YES=1 ;;
            --no-packages) INSTALL_PACKAGES=0 ;;
            --no-reload) RELOAD=0 ;;
            --no-login-theme) LOGIN_THEME=0 ;;
            --only-login-theme) ONLY_LOGIN_THEME=1 ;;
            -h | --help)
                usage
                exit 0
                ;;
            *) die "unknown option: $1 (try --help)" ;;
        esac
        shift
    done
    if [ "$INSTALL_PACKAGES" -eq 0 ]; then
        [ "$APPS" != 1 ] || die "--apps and --no-packages can't be used together"
        APPS=0
    fi
}

cleanup() {
    if [ -n "$WORK_DIR" ]; then
        rm -rf "$WORK_DIR"
    fi
}

os_field() {
    # Prints a field from os-release, or nothing if it's missing.
    (
        # shellcheck disable=SC1091
        . /etc/os-release 2>/dev/null || exit 0
        eval "printf '%s' \"\${$1:-}\""
    )
}

check_system() {
    [ "$(id -u)" -ne 0 ] || die "run this as your normal user, not root (it uses sudo when needed)"
    command -v pacman >/dev/null 2>&1 || die "this installer needs an Arch-based system (pacman not found)"

    case " $(os_field ID) $(os_field ID_LIKE) " in
        *" arch "* | *" cachyos "*) ;;
        *) warn "this doesn't look like Arch or CachyOS, so packages may not be available" ;;
    esac
}

# Use the files next to this script, or clone the repo when piped from curl.
locate_source() {
    local script="${BASH_SOURCE[0]:-}"
    if [ -n "$script" ] && [ -f "$script" ]; then
        local dir
        dir="$(cd "$(dirname "$script")" && pwd)"
        if [ -d "$dir/configs" ]; then
            SOURCE_DIR="$dir"
            return
        fi
    fi

    if ! command -v git >/dev/null 2>&1; then
        [ "$DRY_RUN" -eq 0 ] || die "git is needed to download the configs; install it or run from a clone"
        info "Installing git to download the configs"
        sudo pacman -S --needed --noconfirm git
    fi

    info "Downloading configs from $REPO_URL"
    git clone --quiet --depth 1 "$REPO_URL" "$WORK_DIR/repo" || die "could not download $REPO_URL"
    SOURCE_DIR="$WORK_DIR/repo"
}

wants() {
    [ "$DESKTOP" = "$1" ] || [ "$DESKTOP" = both ]
}

choose_desktop() {
    local answer
    if [ -z "$DESKTOP" ]; then
        DESKTOP=niri
        # stdin is the script itself when piped from curl, so ask on the terminal.
        if [ "$ASSUME_YES" -eq 0 ] && { exec 3</dev/tty; } 2>/dev/null; then
            printf 'Which desktop?\n  1) niri\n  2) Umbriel\n  3) both\nChoose [1]: ' >/dev/tty
            read -r answer <&3 || die "cancelled, nothing was changed"
            exec 3<&-
            case "$answer" in
                "" | 1) DESKTOP=niri ;;
                2) DESKTOP=umbriel ;;
                3) DESKTOP=both ;;
                *) die "choose 1, 2 or 3; nothing was changed" ;;
            esac
        fi
    fi
    info "Desktop: $DESKTOP"
}

choose_apps() {
    local answer
    if [ -z "$APPS" ]; then
        APPS=0
        if [ "$ASSUME_YES" -eq 0 ] && { exec 3</dev/tty; } 2>/dev/null; then
            printf 'Install my apps too (Steam, Discord, OBS, Chimaera and more)? [y/N] ' >/dev/tty
            read -r answer <&3 || die "cancelled, nothing was changed"
            exec 3<&-
            case "$answer" in
                y | Y | yes | YES) APPS=1 ;;
            esac
        fi
    fi
}

# Build the final files in a temp folder that mirrors where they'll go, so they
# can be validated together before anything on the system is touched.
stage_files() {
    STAGE_DIR="$WORK_DIR/stage"
    mkdir -p "$STAGE_DIR/config" "$STAGE_DIR/state/noctalia" "$STAGE_DIR/data/shai_linux"

    cp -r "$SOURCE_DIR/configs/." "$STAGE_DIR/config/"
    # Personal setups kept in the repo; they need software this installer doesn't add.
    rm -rf "$STAGE_DIR/config/niri-goldengate" "$STAGE_DIR/config/sunshine"
    wants umbriel || rm -rf "$STAGE_DIR/config/umbriel"
    if ! wants niri; then
        # The Umbriel config uses these three scripts from the niri folder.
        find "$STAGE_DIR/config/niri" -type f ! -name bt-noctalia-sync \
            ! -name mangohud-toggle ! -name obs-chapter -delete
    fi
    cp -r "$SOURCE_DIR/data/." "$STAGE_DIR/data/"
    cp "$SOURCE_DIR/assets/wallpaper.jpg" "$STAGE_DIR/data/shai_linux/wallpaper.jpg"

    # Some configs need absolute paths, so point them at this user's home.
    local home_escaped file
    home_escaped="$(printf '%s' "$HOME" | sed 's/[&|\\]/\\&/g')"
    while read -r file; do
        sed -i "s|/home/shaiyon/|$home_escaped/|g" "$file"
    done < <(grep -rlI '/home/shaiyon/' "$STAGE_DIR/config" || true)

    local wallpaper="$DATA_DIR/shai_linux/wallpaper.jpg" escaped
    escaped="$(printf '%s' "$wallpaper" | sed 's/[&|\\]/\\&/g')"
    sed "s|__WALLPAPER__|$escaped|g" "$SOURCE_DIR/templates/noctalia-settings.toml" \
        >"$STAGE_DIR/state/noctalia/settings.toml"

    # qt6ct needs an absolute path to the palette Noctalia writes.
    mkdir -p "$STAGE_DIR/config/qt6ct"
    sed "s|__QT_COLORS__|$CONFIG_DIR/qt6ct/colors/noctalia.conf|" "$SOURCE_DIR/templates/qt6ct.conf" \
        >"$STAGE_DIR/config/qt6ct/qt6ct.conf"

    # Monitor settings belong to the machine, so an existing file always wins.
    local display="$CONFIG_DIR/niri/cfg/display.kdl"
    if wants niri && [ -f "$display" ]; then
        cp "$display" "$STAGE_DIR/config/niri/cfg/display.kdl"
    fi
    if wants umbriel && grep -q '^\[output' "$CONFIG_DIR/umbriel/config.toml" 2>/dev/null; then
        warn "your Umbriel config.toml has monitor settings and will be replaced (with a backup); move them to $CONFIG_DIR/umbriel/display.toml to keep them"
    fi
}

uses_sddm() {
    local manager
    manager="$(readlink -f /etc/systemd/system/display-manager.service 2>/dev/null || true)"
    [ "$(basename "$manager")" = "sddm.service" ]
}

# SDDM can't read files in a home folder, so the theme carries its own wallpaper.
stage_login_theme() {
    mkdir -p "$WORK_DIR/login-theme"
    cp "$SOURCE_DIR"/sddm/shai_linux/* "$WORK_DIR/login-theme/"
    cp "$SOURCE_DIR/assets/wallpaper.jpg" "$WORK_DIR/login-theme/wallpaper.jpg"
    printf '[Theme]\nCurrent=shai_linux\n' >"$WORK_DIR/login-theme.conf"
}

login_theme_is_current() {
    [ ! -e "$OLD_LOGIN_THEME_CONF" ] && [ ! -e "$OLD_LOGIN_THEME_DIR" ] &&
        diff -r "$WORK_DIR/login-theme" "$LOGIN_THEME_DIR" >/dev/null 2>&1 &&
        cmp -s "$WORK_DIR/login-theme.conf" "$LOGIN_THEME_CONF"
}

show_login_theme_plan() {
    [ "$LOGIN_THEME" -eq 1 ] || return 0
    if ! uses_sddm; then
        info "Login screen: skipped, this system doesn't use SDDM"
    elif login_theme_is_current; then
        info "Login screen: already up to date"
    else
        info "Login screen: install $LOGIN_THEME_DIR and $LOGIN_THEME_CONF (needs sudo)"
    fi
}

# A failure here only warns, because the desktop itself is already installed.
install_login_theme() {
    [ "$LOGIN_THEME" -eq 1 ] || return 0
    uses_sddm || return 0
    login_theme_is_current && return 0

    info "Installing the login screen (sudo may ask for your password)"
    if ! sudo install -Dm644 -t "$LOGIN_THEME_DIR" "$WORK_DIR"/login-theme/* ||
        ! sudo install -Dm644 "$WORK_DIR/login-theme.conf" "$LOGIN_THEME_CONF"; then
        warn "could not install the login screen; run install.sh --only-login-theme to retry"
        return 0
    fi
    if ! sudo rm -f "$OLD_LOGIN_THEME_CONF" || ! sudo rm -rf "$OLD_LOGIN_THEME_DIR"; then
        warn "could not remove the old login screen; run install.sh --only-login-theme to retry"
        return 0
    fi

    # The main config file overrides sddm.conf.d.
    if grep -Eq '^[[:space:]]*Current=.' /etc/sddm.conf 2>/dev/null; then
        warn "/etc/sddm.conf sets its own theme, so remove its Current= line to use this one"
    fi
    info "Login screen installed; it appears the next time SDDM starts"
}

# Prints the package names in the given lists, without comments and blank lines.
read_lists() {
    sed 's/#.*//; s/[[:space:]]//g; /^$/d' "$@"
}

find_missing_packages() {
    local pkg
    local wanted=() lists=("$SOURCE_DIR/packages.txt")
    if wants niri; then lists+=("$SOURCE_DIR/packages-niri.txt"); fi
    if wants umbriel; then lists+=("$SOURCE_DIR/packages-umbriel.txt"); fi
    mapfile -t wanted < <(read_lists "${lists[@]}")

    # The fish config loads CachyOS's defaults when they're available.
    if [ "$(os_field ID)" = "cachyos" ]; then
        wanted+=(cachyos-fish-config)
    fi

    MISSING_PACKAGES=()
    for pkg in "${wanted[@]}"; do
        if ! pacman -Qq "$pkg" >/dev/null 2>&1; then
            MISSING_PACKAGES+=("$pkg")
        fi
    done
}

find_missing_apps() {
    local pkg wanted=()
    [ "$APPS" -eq 1 ] || return 0
    mapfile -t wanted < <(read_lists "$SOURCE_DIR/packages-apps.txt")
    if [ "$(os_field ID)" = "cachyos" ]; then
        wanted+=(cachyos-gaming-meta)
    fi

    for pkg in "${wanted[@]}"; do
        if pacman -Qq "$pkg" >/dev/null 2>&1; then
            continue
        elif pacman -Si "$pkg" >/dev/null 2>&1; then
            REPO_APPS+=("$pkg")
        else
            AUR_APPS+=("$pkg")
        fi
    done
}

show_apps_plan() {
    [ "$APPS" -eq 1 ] || return 0
    [ "${#REPO_APPS[@]}" -eq 0 ] || info "Apps to install: ${REPO_APPS[*]}"
    [ "${#AUR_APPS[@]}" -eq 0 ] || info "Apps to install from the AUR: ${AUR_APPS[*]}"
    if [ -e "$CHIMAERA_APP" ]; then
        info "Chimaera: already installed"
    else
        info "Chimaera: download the latest release to $CHIMAERA_APP"
    fi
}

# The desktop is already installed by now, so a failed app only warns.
install_apps() {
    [ "$APPS" -eq 1 ] || return 0
    local pkg helper failed=() flags=(-S --needed) input=/dev/tty

    if [ "${#REPO_APPS[@]}" -gt 0 ]; then
        info "Installing apps (sudo may ask for your password)"
        sudo pacman -S --needed --noconfirm "${REPO_APPS[@]}" || failed+=("${REPO_APPS[@]}")
    fi

    if [ "${#AUR_APPS[@]}" -gt 0 ]; then
        helper="$(command -v paru || command -v yay || true)"
        if [ -z "$helper" ] && pacman -Si paru >/dev/null 2>&1; then
            sudo pacman -S --needed --noconfirm paru || true
            helper="$(command -v paru || true)"
        fi
        if [ -z "$helper" ]; then
            warn "AUR apps need paru or yay; install one and run this again"
            failed+=("${AUR_APPS[@]}")
        else
            # Without --yes, the helper shows each AUR build script for review.
            if [ "$ASSUME_YES" -eq 1 ]; then
                flags+=(--noconfirm)
                input=/dev/null
            fi
            # One at a time, so one broken package doesn't block the others.
            for pkg in "${AUR_APPS[@]}"; do
                info "Installing $pkg from the AUR"
                "$helper" "${flags[@]}" "$pkg" <"$input" || failed+=("$pkg")
            done
        fi
    fi

    install_chimaera || failed+=(chimaera)

    if [ "${#failed[@]}" -gt 0 ]; then
        warn "these apps were not installed: ${failed[*]}"
        warn "run the installer again with --apps to retry"
    fi
}

install_chimaera() {
    local url digest file="$WORK_DIR/chimaera.appimage" entry="$DATA_DIR/applications/chimaera.desktop"
    [ ! -e "$CHIMAERA_APP" ] || return 0

    info "Downloading Chimaera"
    read -r url digest < <(curl -fsSL "$CHIMAERA_RELEASES" | jq -r '
        [.[] | select((.tag_name | startswith("chimaera-v")) and (.draft or .prerelease | not))][0].assets[]
        | select(.name | endswith("amd64.AppImage")) | "\(.browser_download_url) \(.digest)"') || return 1
    curl -fL --progress-bar -o "$file" "$url" || return 1
    printf '%s  %s\n' "${digest#sha256:}" "$file" | sha256sum --check --quiet || return 1
    install -Dm755 "$file" "$CHIMAERA_APP" || return 1

    [ ! -e "$entry" ] || return 0
    mkdir -p "$(dirname "$entry")" || return 1
    printf '%s\n' '[Desktop Entry]' 'Type=Application' 'Name=Chimaera' 'Comment=Game launcher' \
        "Exec=\"$CHIMAERA_APP\"" 'Icon=applications-games' 'Categories=Game;' \
        'StartupWMClass=chimaera' >"$entry"
}

target_for() {
    # Maps a staged path such as config/niri/config.kdl to its real location.
    case "$1" in
        config/*) printf '%s/%s' "$CONFIG_DIR" "${1#config/}" ;;
        state/*) printf '%s/%s' "$STATE_DIR" "${1#state/}" ;;
        data/*) printf '%s/%s' "$DATA_DIR" "${1#data/}" ;;
        *) die "unexpected staged path: $1" ;;
    esac
}

staged_files() {
    (cd "$STAGE_DIR" && find . -type f | sed 's|^\./||' | sort)
}

show_plan() {
    local rel target new=0 changed=0 same=0

    if [ "$INSTALL_PACKAGES" -eq 1 ]; then
        if [ "${#MISSING_PACKAGES[@]}" -gt 0 ]; then
            info "Packages to install: ${MISSING_PACKAGES[*]}"
        else
            info "All packages are already installed"
        fi
    fi

    while read -r rel; do
        target="$(target_for "$rel")"
        if [ ! -e "$target" ]; then
            printf '   new      %s\n' "$target"
            new=$((new + 1))
        elif ! cmp -s "$STAGE_DIR/$rel" "$target"; then
            printf '   replace  %s\n' "$target"
            changed=$((changed + 1))
        else
            same=$((same + 1))
        fi
    done < <(staged_files)

    info "Files: $new new, $changed replaced (backed up first), $same already up to date"
}

confirm() {
    [ "$ASSUME_YES" -eq 0 ] || return 0

    # stdin is the script itself when piped from curl, so ask on the terminal.
    if ! { exec 3</dev/tty; } 2>/dev/null; then
        die "no terminal to ask for confirmation; re-run with --yes"
    fi

    local answer
    printf 'Continue? [y/N] ' >/dev/tty
    read -r answer <&3
    exec 3<&-
    case "$answer" in
        y | Y | yes | YES) ;;
        *) die "cancelled, nothing was changed" ;;
    esac
}

install_packages() {
    [ "$INSTALL_PACKAGES" -eq 1 ] || return 0
    [ "${#MISSING_PACKAGES[@]}" -gt 0 ] || return 0

    info "Installing packages (sudo may ask for your password)"
    if ! sudo pacman -S --needed --noconfirm "${MISSING_PACKAGES[@]}"; then
        die "package install failed and no configs were changed; if your package lists are out of date, run 'sudo pacman -Syu' and try again"
    fi
}

validate_staged() {
    local output

    if ! wants niri; then
        :
    elif command -v niri >/dev/null 2>&1; then
        if ! output="$(niri validate -c "$STAGE_DIR/config/niri/config.kdl" 2>&1)"; then
            printf '%s\n' "$output" >&2
            die "the niri config failed validation, nothing was changed"
        fi
        info "niri config is valid"
    else
        [ "$DRY_RUN" -eq 1 ] || die "niri isn't installed, so the config can't be validated"
        warn "niri isn't installed yet, skipping its validation"
    fi

    if ! wants umbriel; then
        :
    elif command -v umbriel >/dev/null 2>&1; then
        if ! output="$(umbriel config validate -c "$STAGE_DIR/config/umbriel/config.toml" 2>&1)"; then
            printf '%s\n' "$output" >&2
            die "the Umbriel config failed validation, nothing was changed"
        fi
        info "Umbriel config is valid"
    else
        [ "$DRY_RUN" -eq 1 ] || die "umbriel isn't installed, so the config can't be validated"
        warn "umbriel isn't installed yet, skipping its validation"
    fi

    if command -v noctalia >/dev/null 2>&1; then
        if ! output="$(noctalia config validate "$STAGE_DIR/config/noctalia/config.toml" 2>&1)"; then
            printf '%s\n' "$output" >&2
            die "the Noctalia config failed validation, nothing was changed"
        fi
        info "Noctalia config is valid"
    else
        [ "$DRY_RUN" -eq 1 ] || die "noctalia isn't installed, so the config can't be validated"
        warn "noctalia isn't installed yet, skipping its validation"
    fi
}

# Keeps backups made before the repo was renamed next to the new ones.
move_old_folders() {
    local dir
    for dir in "$STATE_DIR" "$DATA_DIR"; do
        if [ -d "$dir/shai_niri" ] && [ ! -e "$dir/shai_linux" ]; then
            mv "$dir/shai_niri" "$dir/shai_linux"
        fi
    done
}

install_files() {
    local rel target backed_up=0

    while read -r rel; do
        target="$(target_for "$rel")"
        if cmp -s "$STAGE_DIR/$rel" "$target"; then
            continue
        fi
        if [ -e "$target" ]; then
            install -Dm644 "$target" "$BACKUP_DIR/$rel"
            backed_up=$((backed_up + 1))
        fi
        # Scripts such as niri/hz-cycle keep their executable bit.
        if [ -x "$STAGE_DIR/$rel" ]; then
            install -Dm755 "$STAGE_DIR/$rel" "$target"
        else
            install -Dm644 "$STAGE_DIR/$rel" "$target"
        fi
    done < <(staged_files)

    mkdir -p "$HOME/Pictures/Screenshots" "$HOME/Pictures/Wallpapers"

    # The presets are already in place, so skip Noctalia's first-run wizard.
    touch "$STATE_DIR/noctalia/.setup-complete"

    if [ "$backed_up" -gt 0 ]; then
        info "Backed up $backed_up replaced file(s) to $BACKUP_DIR"
    fi
}

# The Adwaita-for-Steam theme's CSS nesting makes Steam restyle about 5x slower;
# flatten.js rewrites it into plain selectors. A failure only warns.
speed_up_steam_theme() {
    local tool="$DATA_DIR/steam-adwaita-flatten"
    if [ ! -d "$DATA_DIR/Steam/steamui/adwaita" ]; then
        info "Steam theme speed-up: skipped, Adwaita for Steam isn't installed"
        return 0
    fi
    if ! command -v npm >/dev/null 2>&1 || ! command -v node >/dev/null 2>&1; then
        warn "Steam theme speed-up needs nodejs and npm; install them and re-run"
        return 0
    fi
    info "Speeding up the Adwaita Steam theme"
    if npm install --prefix "$tool" --no-audit --no-fund --silent >/dev/null &&
        node "$tool/flatten.js"; then
        info "Restart Steam to use it; re-run after every theme update: node $tool/flatten.js"
    else
        warn "could not speed up the Steam theme; run: node $tool/flatten.js"
    fi
}

reload_desktop() {
    [ "$RELOAD" -eq 1 ] || return 0

    # niri and Umbriel watch their own config files. Noctalia needs telling.
    if pgrep -x noctalia >/dev/null 2>&1; then
        noctalia msg config-reload >/dev/null 2>&1 || warn "could not reload Noctalia"
        noctalia msg color-scheme-set custom Soft >/dev/null 2>&1 || warn "could not set the Noctalia theme"
        info "Reloaded Noctalia"
    fi
}

finish() {
    info "Done"
    if [ "$(basename "${SHELL:-}")" != "fish" ]; then
        printf '   To make fish your default shell, run: chsh -s /usr/bin/fish\n'
    fi
    case "$DESKTOP" in
        niri) printf '   To use it, choose niri on your login screen.\n' ;;
        umbriel) printf '   To use it, choose Umbriel on your login screen.\n' ;;
        both) printf '   To use it, choose niri or Umbriel on your login screen.\n' ;;
    esac
}

main() {
    parse_args "$@"
    check_system

    WORK_DIR="$(mktemp -d)"
    trap cleanup EXIT

    locate_source
    stage_login_theme

    if [ "$ONLY_LOGIN_THEME" -eq 1 ]; then
        [ "$LOGIN_THEME" -eq 1 ] || die "--no-login-theme and --only-login-theme can't be used together"
        uses_sddm || die "this system doesn't use SDDM"
        show_login_theme_plan
        if [ "$DRY_RUN" -eq 1 ]; then
            info "Dry run, nothing was changed"
            return
        fi
        login_theme_is_current || confirm
        install_login_theme
        return
    fi

    choose_desktop
    choose_apps
    stage_files
    find_missing_packages
    find_missing_apps
    show_plan
    show_apps_plan
    show_login_theme_plan

    if [ "$DRY_RUN" -eq 1 ]; then
        validate_staged
        info "Dry run, nothing was changed"
        return
    fi

    confirm
    install_packages
    validate_staged
    move_old_folders
    install_files
    install_login_theme
    install_apps
    speed_up_steam_theme
    reload_desktop
    finish
}

main "$@"
