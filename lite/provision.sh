#!/bin/bash
set -euo pipefail
# shellcheck source=../lib/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
need_root

echo "== Sushi Linux: lite role (XFCE, for old hardware) =="
log "installing lite packages"
install_pkgs "$SUSHI_ROOT/lite/packages.txt"
log "enabling SDDM"
systemctl enable sddm
echo "✓ lite role complete — reboot and pick the Xfce session at the login screen"
