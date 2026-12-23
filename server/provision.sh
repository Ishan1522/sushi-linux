#!/bin/bash
set -euo pipefail
# shellcheck source=../lib/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
need_root

SERVER="$SUSHI_ROOT/server"
echo "== Sushi Linux: server role =="

install_packages() {
    log "installing server packages"
    install_pkgs "$SERVER/packages.txt"
}

setup_ssh() {
    log "enabling SSH"
    svc_enable sshd
}

setup_firewall() {
    log "installing firewall (default-deny inbound; SSH + Tailscale allowed)"
    if packaged; then
        svc_enable sushi-firewall   # unit + rules shipped by sushi-server
    else
        install -Dm644 "$SERVER/etc/nftables-sushi.conf" /etc/nftables.conf
        svc_enable nftables
    fi
}

setup_docker() {
    log "enabling Docker"
    svc_enable docker
    add_user_to_group docker
}

setup_tailscale() {
    log "enabling Tailscale"
    svc_enable tailscaled
    echo "  ⚠ run 'sudo tailscale up' to authenticate this machine"
}

main() {
    install_packages
    setup_ssh
    setup_firewall
    setup_docker
    setup_tailscale
    echo "✓ server role complete"
}

main
