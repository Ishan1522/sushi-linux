#!/bin/bash
set -euo pipefail
# shellcheck source=../lib/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
# shellcheck source=../lib/hw.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/hw.sh"
need_root

DESKTOP="$SUSHI_ROOT/desktop"
echo "== Sushi Linux: desktop role (KDE Plasma) =="

install_packages() {
    log "installing desktop packages"
    install_pkgs "$DESKTOP/packages.txt"
    install_gpu_drivers
}

setup_apps() {
    log "enabling Bluetooth and adding the Flathub app store"
    svc_enable bluetooth
    # non-fatal: needs the network, and Discover still works for the rest without it
    if ! flatpak remote-add --system --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo; then
        warn "could not add Flathub now; add it later with:"
        warn "  flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo"
    fi
}

setup_look() {
    log "installing the Sushi theme, wallpapers and defaults"
    if ! packaged; then
        cp -r "$DESKTOP/rootfs/." /
        chmod 755 /usr/bin/sushi-first-login
    fi
    install_wallpapers "$SUSHI_ROOT/assets/wallpapers"
    if ! packaged; then install_neon_theme "$SUSHI_ROOT/assets/neon"; fi
    install -dm755 /etc/sushi
    # first run only: never override a level the user chose with `sushi effects`
    # first run only: the default look is Sushi Neon (switch with `sushi theme classic`)
    if [ ! -f /etc/sushi/theme ]; then echo neon > /etc/sushi/theme; fi
    if [ ! -f /etc/sushi/perf ]; then
        hw_perf_tier > /etc/sushi/perf
    fi
    log "effects level: $(cat /etc/sushi/perf)  (change with: sushi effects full|light)"
}

setup_session() {
    log "setting the login theme, default cursor and session"
    set_default_cursor
    install_sddm_theme "$SUSHI_ROOT/assets/sddm-theme" "$SUSHI_ROOT/assets/wallpapers/sushi.png"
    if [ "$(cat /etc/sushi/theme)" = neon ] && [ -f /usr/share/sddm/themes/sushi-neon/Main.qml ]; then
        set_sddm_theme sushi-neon
    fi
    sddm_default_session /usr/share/wayland-sessions/plasma.desktop
}

main() {
    install_packages
    setup_apps
    setup_look
    setup_session
    log "enabling SDDM"
    systemctl enable sddm   # never --now: don't kill a running session
    echo "✓ desktop role complete — reboot to reach the SDDM login screen"
    echo "  Your first login sets the wallpaper and pins Firefox, Files, Terminal,"
    echo "  VS Code, the app store and Settings to the taskbar."
    echo "  Plasma wants working graphics; if it won't start, run:  sushi apply lite"
}

main
