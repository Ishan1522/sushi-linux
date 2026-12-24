# shellcheck shell=bash
# Shared helpers for Sushi Linux provisioning. Source this; don't run it.

SUSHI_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

log()  { printf '→ %s\n' "$*"; }
warn() { printf '⚠ %s\n' "$*" >&2; }
die()  { printf '✗ %s\n' "$*" >&2; exit 1; }

need_root() {
    [ "$(id -u)" -eq 0 ] || die "run as root (try: sudo $0)"
}

# Enable a unit; also start it when systemd is actually running
# (i.e. not inside the installer's arch-chroot, where the live ISO's systemd
# is visible but isn't ours).
svc_enable() {
    if [ -d /run/systemd/system ] && ! systemd-detect-virt --chroot --quiet; then
        systemctl enable --now "$@"
    else
        systemctl enable "$@"
    fi
}

# Install every package listed in a file (blank lines and # comments allowed).
install_pkgs() {
    local list="$1"
    [ -f "$list" ] || die "package list not found: $list"
    grep -vE '^[[:space:]]*(#|$)' "$list" | pacman -Syu --needed --noconfirm -
}

# The human account that dotfiles / group membership apply to.
target_user() {
    local u="${SUSHI_USER:-${SUDO_USER:-}}"
    if [ -z "$u" ] || [ "$u" = root ]; then
        return 1
    fi
    id "$u" >/dev/null 2>&1 || return 1
    printf '%s' "$u"
}

# stow_as_user <stow-dir> <package...>  — symlink dotfiles into the user's $HOME
stow_as_user() {
    local dir="$1"; shift
    local user home
    if ! user="$(target_user)"; then
        warn "no non-root user (set SUSHI_USER); skipping dotfiles: $*"
        return 0
    fi
    home="$(getent passwd "$user" | cut -d: -f6)"
    # Make ~/.config (and friends) real directories. Otherwise stow "folds" the first
    # package into a single ~/.config symlink, and every later package from another
    # stow dir fails with "existing target is not owned by stow". Heal a link left
    # behind by an older run too.
    local d
    for d in .config .local .local/share; do
        if [ -L "$home/$d" ]; then runuser -u "$user" -- rm "$home/$d"; fi
        runuser -u "$user" -- mkdir -p "$home/$d"
    done
    if ! runuser -u "$user" -- stow --restow --no-folding -d "$dir" -t "$home" "$@"; then
        warn "could not link dotfiles ($*) — a file in $home is in the way; the rest of setup continues"
    fi
}

add_user_to_group() {
    local group="$1" user
    if user="$(target_user)"; then
        usermod -aG "$group" "$user"
    else
        warn "no non-root user; not adding anyone to '$group'"
    fi
}

machine_info() {
    local iface mac ip4 pretty
    iface="$(ip route show default 2>/dev/null | awk '/default/ {print $5; exit}' || true)"
    pretty="$(. /etc/os-release 2>/dev/null && printf '%s' "${PRETTY_NAME:-unknown}")"

    echo ""
    echo "===== Sushi Linux: Machine Info ====="
    echo "OS:           $pretty"
    echo "Kernel:       $(uname -r)"
    echo "Hostname:     $(cat /etc/hostname 2>/dev/null || hostname)"
    if [ -n "$iface" ]; then
        mac="$(cat "/sys/class/net/$iface/address" 2>/dev/null || echo '?')"
        ip4="$(ip -4 -o addr show "$iface" 2>/dev/null | awk '{print $4; exit}')"
        echo "Interface:    $iface"
        echo "MAC address:  $mac"
        echo "IP address:   ${ip4:-none}"
    else
        echo "Network:      no default route"
    fi
    if command -v tailscale >/dev/null 2>&1 && tailscale ip -4 >/dev/null 2>&1; then
        echo "Tailscale IP: $(tailscale ip -4 | head -n1)"
    fi
    echo "======================================"
}

# True when the sushi-* packages already provided branding, the CLI and dotfiles.
packaged() { [ "${SUSHI_PACKAGED:-0}" = 1 ]; }

# Newer GRUB adds one "(EFI BootNext)" menu entry per firmware boot entry
# (BootManagerMenuApp, the disk, the DVD, ...). That's clutter; turn the generator
# off by removing its executable bit (GRUB's documented way to disable a grub.d script).
# "UEFI Firmware Settings" comes from a different script and stays.
disable_grub_bootnext() {
    [ -f /etc/grub.d/31_efi_bootnext ] && chmod -x /etc/grub.d/31_efi_bootnext
    return 0
}

# set_grub_var NAME VALUE — set (or replace, even if commented out) a line in /etc/default/grub
set_grub_var() {
    local name="$1" value="$2"
    sed -i -e "/^#\?${name}=/d" /etc/default/grub
    printf '%s=%s\n' "$name" "$value" >> /etc/default/grub
}

# Use Adwaita as the default cursor theme (X11, Wayland and SDDM all fall back to it).
# Without a theme you get the bare "X" cursor.
set_default_cursor() {
    install -dm755 /usr/share/icons/default
    printf '[Icon Theme]\nInherits=Adwaita\n' > /usr/share/icons/default/index.theme
    install -dm755 /etc/sddm.conf.d
    printf '[Theme]\nCursorTheme=Adwaita\n' > /etc/sddm.conf.d/10-sushi-cursor.conf
}

# GPU userspace drivers for whatever GPU is present (Intel / AMD; NVIDIA uses nouveau via mesa)
install_gpu_drivers() {
    command -v lspci >/dev/null 2>&1 || { warn "lspci missing; skipping GPU driver detection"; return 0; }
    local gpu pkgs=()
    gpu="$(lspci | grep -Ei 'vga|3d|display' | tr '[:upper:]' '[:lower:]' || true)"
    case "$gpu" in
        *intel*)              pkgs+=(vulkan-intel intel-media-driver) ;;
        *amd*|*ati*|*radeon*) pkgs+=(vulkan-radeon) ;;
        *nvidia*)             warn "NVIDIA GPU detected: using the open nouveau driver from mesa." \
                                   "For the proprietary driver see the Arch wiki (NVIDIA)." ;;
        *)                    warn "unrecognised GPU; relying on generic mesa" ;;
    esac
    if [ "${#pkgs[@]}" -gt 0 ]; then
        log "GPU drivers: ${pkgs[*]}"
        pacman -S --needed --noconfirm "${pkgs[@]}"
    fi
}

# Install every PNG in <dir> as a wallpaper: plain files for Hyprland/XFCE and
# KDE wallpaper packages (so they show up in Settings -> Wallpaper).
install_wallpapers() {
    local dir="$1" f name id label
    for f in "$dir"/*.png; do
        [ -f "$f" ] || continue
        name="$(basename "$f" .png)"
        install -Dm644 "$f" "/usr/share/backgrounds/sushi/$name.png"
        if [ "$name" = sushi ]; then id="Sushi"; label="Sushi"; else id="Sushi-$name"; label="Sushi ${name^}"; fi
        install -Dm644 "$f" "/usr/share/wallpapers/$id/contents/images/2560x1440.png"
        printf '{\n  "KPlugin": {\n    "Id": "%s",\n    "Name": "%s",\n    "Authors": [{ "Name": "Sushi Linux" }]\n  }\n}\n' \
            "$id" "$label" > "/usr/share/wallpapers/$id/metadata.json"
    done
}

# Install the Sushi SDDM login theme: install_sddm_theme <theme dir> <wallpaper.png>
install_sddm_theme() {
    local src="$1" wall="$2" dest=/usr/share/sddm/themes/sushi
    [ -f "$src/Main.qml" ] || { warn "SDDM theme not found in $src"; return 0; }
    install -dm755 "$dest" /etc/sddm.conf.d
    cp -r "$src"/. "$dest"/
    [ -f "$wall" ] && install -Dm644 "$wall" "$dest/background.png"
    printf '[Theme]\nCurrent=sushi\nCursorTheme=Adwaita\n' > /etc/sddm.conf.d/20-sushi-theme.conf
}

# Copy the Sushi Neon theme (colours, wallpaper, Plasma look-and-feel, Konsole profile,
# SDDM theme, Plymouth theme) under <root>/usr/share: install_neon_theme <assets/neon> [root]
install_neon_theme() {
    local src="$1" root="${2:-}" d
    [ -d "$src/look-and-feel" ] || { warn "Sushi Neon theme not found in $src"; return 0; }
    for d in color-schemes wallpapers konsole; do
        install -dm755 "$root/usr/share/$d"
        cp -r "$src/$d/." "$root/usr/share/$d/"
    done
    install -dm755 "$root/usr/share/plasma/look-and-feel" "$root/usr/share/sddm/themes" "$root/usr/share/plymouth/themes"
    cp -r "$src/look-and-feel/." "$root/usr/share/plasma/look-and-feel/"
    cp -r "$src/sddm/." "$root/usr/share/sddm/themes/"
    cp -r "$src/plymouth/." "$root/usr/share/plymouth/themes/"
}

# Choose which installed SDDM theme the login screen uses: set_sddm_theme <sushi|sushi-neon>
set_sddm_theme() {
    install -dm755 /etc/sddm.conf.d
    printf '[Theme]\nCurrent=%s\nCursorTheme=Adwaita\n' "$1" > /etc/sddm.conf.d/20-sushi-theme.conf
}

# Pre-select the login session in SDDM's greeter: sddm_default_session <.desktop path>
# (SDDM would otherwise pick whichever it lists first, which can be a broken session)
sddm_default_session() {
    local session="$1"
    [ -f "$session" ] || { warn "session file not found: $session"; return 0; }
    install -dm755 /var/lib/sddm
    printf '[Last]\nSession=%s\n' "$session" > /var/lib/sddm/state.conf
    if id sddm >/dev/null 2>&1; then chown -R sddm:sddm /var/lib/sddm; fi
}
