#!/bin/bash
set -euo pipefail
# shellcheck source=../lib/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
# shellcheck source=../lib/hw.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/hw.sh"
need_root

DESKTOP="$SUSHI_ROOT/hyprland"
echo "== Sushi Linux: hyprland role (tiling desktop) =="

install_packages() {
    log "installing desktop packages"
    install_pkgs "$DESKTOP/packages.txt"
}

setup_dotfiles() {
    log "linking desktop dotfiles"
    stow_as_user "$DESKTOP/dotfiles" hypr mako waybar kitty wofi
}

setup_look() {
    log "installing the wallpaper and choosing an effects level"
    install -Dm644 "$SUSHI_ROOT/assets/wallpapers/sushi.png" /usr/share/backgrounds/sushi/sushi.png
    install -dm755 /etc/sushi
    # first run only: never override a level the user chose with `sushi effects`
    if [ ! -f /etc/sushi/perf ]; then
        hw_perf_tier > /etc/sushi/perf
    fi
    log "effects level: $(cat /etc/sushi/perf)  (change with: sushi effects full|light)"
}

setup_session() {
    log "setting the default cursor theme and login session"
    set_default_cursor
    install_sddm_theme "$DESKTOP/sddm-theme" "$SUSHI_ROOT/assets/wallpapers/sushi.png"
    sddm_default_session /usr/share/wayland-sessions/hyprland.desktop
}

enable_sddm() {
    log "enabling SDDM"
    systemctl enable sddm   # never --now: don't kill the running session
}

main() {
    install_packages
    install_gpu_drivers
    if packaged; then log "dotfiles come from /etc/skel (sushi-desktop)"; else setup_dotfiles; fi
    setup_look
    setup_session
    enable_sddm
    echo "✓ hyprland role complete — reboot to reach the SDDM login screen"
    echo "  Hyprland needs a GPU with OpenGL ES 3.0. If it won't start on this"
    echo "  hardware, run:  sushi apply desktop"
}

main
