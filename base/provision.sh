#!/bin/bash
set -euo pipefail
# shellcheck source=../lib/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
# shellcheck source=../lib/hw.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/hw.sh"
need_root

BASE="$SUSHI_ROOT/base"
echo "== Sushi Linux: base provision =="

install_packages() {
    log "installing base packages"
    install_pkgs "$BASE/packages.txt"
}

install_hardware_extras() {
    local pkgs=() svcs=() line
    while read -r line; do [ -n "$line" ] && pkgs+=("$line"); done < <(hw_extra_packages)
    while read -r line; do [ -n "$line" ] && svcs+=("$line"); done < <(hw_extra_services)
    if [ "${#pkgs[@]}" -gt 0 ]; then
        log "hardware-specific packages: ${pkgs[*]}"
        pacman -S --needed --noconfirm "${pkgs[@]}"
    fi
    if [ "${#svcs[@]}" -gt 0 ]; then
        svc_enable "${svcs[@]}"
    fi
    if hw_dell_aio_osd; then
        log "Dell all-in-one: enabling the HDMI-in input switch button"
        if ! packaged; then
            install -Dm755 "$BASE/dell-aio-osd/sushi-dell-aio-osd" /usr/lib/sushi/sushi-dell-aio-osd
            install -Dm644 "$BASE/dell-aio-osd/sushi-dell-aio-osd.service" /usr/lib/systemd/system/sushi-dell-aio-osd.service
        fi
        svc_enable sushi-dell-aio-osd
    fi
}

enable_services() {
    log "enabling services"
    svc_enable NetworkManager
    svc_enable systemd-timesyncd
    svc_enable fstrim.timer
}

apply_branding() {
    log "applying Sushi Linux branding"
    # /etc/os-release is normally a symlink into /usr/lib; replace it with ours
    rm -f /etc/os-release
    install -Dm644 "$BASE/etc/os-release" /etc/os-release
    install -Dm644 "$BASE/etc/issue" /etc/issue
    install -Dm644 "$BASE/etc/motd" /etc/motd
    install -Dm644 "$BASE/etc/zram-generator.conf" /etc/systemd/zram-generator.conf
    if [ -f /etc/default/grub ]; then
        sed -i 's/^GRUB_DISTRIBUTOR=.*/GRUB_DISTRIBUTOR="Sushi"/' /etc/default/grub
        theme_grub
        disable_grub_bootnext
        # refresh the menu on an already-booting system (the installer runs grub-mkconfig itself)
        if [ -f /boot/grub/grub.cfg ] && command -v grub-mkconfig >/dev/null 2>&1; then
            grub-mkconfig -o /boot/grub/grub.cfg >/dev/null 2>&1 || warn "grub-mkconfig failed"
        fi
    fi
}

# Install the Sushi GRUB theme and colours. Takes effect on the next grub-mkconfig.
theme_grub() {
    install -Dm644 "$BASE/etc/grub-theme/theme.txt" /boot/grub/themes/sushi/theme.txt
    set_grub_var GRUB_THEME '"/boot/grub/themes/sushi/theme.txt"'
    set_grub_var GRUB_COLOR_NORMAL '"light-gray/black"'
    set_grub_var GRUB_COLOR_HIGHLIGHT '"light-red/black"'
    set_grub_var GRUB_GFXMODE '"auto"'
}

install_tools() {
    log "installing the sushi CLI and boot splash"
    install -Dm755 "$SUSHI_ROOT/bin/sushi" /usr/local/bin/sushi
    if command -v cc >/dev/null 2>&1; then
        cc -O2 -o /usr/local/bin/sushi-splash "$SUSHI_ROOT/sushi.c" -lm \
            || warn "could not build sushi-splash (continuing)"
    else
        warn "no C compiler found; skipping sushi-splash"
    fi
}

setup_dotfiles() {
    log "linking dotfiles"
    stow_as_user "$BASE/dotfiles" zsh fastfetch
}

main() {
    install_packages
    install_hardware_extras
    enable_services
    if packaged; then
        log "sushi-base package already provides branding, CLI and dotfiles"
    else
        apply_branding
        install_tools
        setup_dotfiles
    fi
    if [ -d /run/systemd/system ] && ! systemd-detect-virt --chroot --quiet; then machine_info; fi
    echo "✓ base provision complete"
}

main
