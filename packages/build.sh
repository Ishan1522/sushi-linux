#!/bin/bash
# Build every Sushi Linux package into ./repo and generate a pacman repo database.
# Run as a NORMAL user on an Arch host (makepkg refuses root). needs: base-devel, pacman-contrib
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export SUSHI_SRC="$REPO"
export PKGDEST="$REPO/repo"
mkdir -p "$PKGDEST"

for p in sushi-release sushi-base sushi-desktop sushi-hyprland sushi-lite sushi-server; do
    echo "→ building $p"
    (cd "$REPO/packages/$p" && makepkg -f --nodeps --noconfirm)
done

rm -f "$PKGDEST"/sushi.db* "$PKGDEST"/sushi.files*
repo-add "$PKGDEST/sushi.db.tar.zst" "$PKGDEST"/*.pkg.tar.zst
echo "✓ repo ready in $PKGDEST — see packages/pacman-repo.conf.example"
