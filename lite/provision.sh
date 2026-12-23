#!/bin/bash
set -euo pipefail
# shellcheck source=../lib/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
need_root

echo "== Sushi Linux: lite role (XFCE, for old hardware) =="
log "installing lite packages"
install_pkgs "$SUSHI_ROOT/lite/packages.txt"
log "setting the default cursor theme and login session"
set_default_cursor
# xfce4-session also ships an "Xfce on Wayland" session that needs a Wayland
# compositor we don't install; it just crashes the greeter. Hide it.
if ! grep -q 'xfce-wayland.desktop' /etc/pacman.conf; then
    sed -i '/^\[options\]/a NoExtract = usr/share/wayland-sessions/xfce-wayland.desktop' /etc/pacman.conf
fi
rm -f /usr/share/wayland-sessions/xfce-wayland.desktop
install_sddm_theme "$SUSHI_ROOT/desktop/sddm-theme" "$SUSHI_ROOT/desktop/wallpapers/sushi.png"
sddm_default_session /usr/share/xsessions/xfce.desktop
log "enabling SDDM"
systemctl enable sddm
echo "✓ lite role complete — reboot and pick the Xfce session at the login screen"
