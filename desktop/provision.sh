#!/bin/bash
set -euo pipefail
# shellcheck source=../lib/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
# shellcheck source=../lib/hw.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/hw.sh"
need_root

DESKTOP="$SUSHI_ROOT/desktop"
echo "== Sushi Linux: desktop role =="

install_packages() {
    log "installing desktop packages"
    install_pkgs "$DESKTOP/packages.txt"
}

install_gpu_drivers() {
    command -v lspci >/dev/null 2>&1 || { warn "lspci missing; skipping GPU driver detection"; return 0; }
    local gpu pkgs=()
    gpu="$(lspci | grep -Ei 'vga|3d|display' | tr '[:upper:]' '[:lower:]' || true)"
    case "$gpu" in
        *intel*)            pkgs+=(vulkan-intel intel-media-driver) ;;
        *amd*|*ati*|*radeon*) pkgs+=(vulkan-radeon) ;;
        *nvidia*)           warn "NVIDIA GPU detected: using the open nouveau driver from mesa." \
                                 "For the proprietary driver see the Arch wiki (NVIDIA + Hyprland)." ;;
        *)                  warn "unrecognised GPU; relying on generic mesa" ;;
    esac
    if [ "${#pkgs[@]}" -gt 0 ]; then
        log "GPU drivers: ${pkgs[*]}"
        pacman -S --needed --noconfirm "${pkgs[@]}"
    fi
}

setup_dotfiles() {
    log "linking desktop dotfiles"
    stow_as_user "$DESKTOP/dotfiles" hypr mako waybar kitty wofi
}

setup_look() {
    log "installing the wallpaper and choosing an effects level"
    install -Dm644 "$DESKTOP/wallpapers/sushi.png" /usr/share/backgrounds/sushi/sushi.png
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
    install_sddm_theme "$DESKTOP/sddm-theme" "$DESKTOP/wallpapers/sushi.png"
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
    echo "✓ desktop role complete — reboot to reach the SDDM login screen"
    echo "  Hyprland needs a GPU with OpenGL ES 3.0. If it won't start on this"
    echo "  hardware, run:  sushi apply lite"
}

main
