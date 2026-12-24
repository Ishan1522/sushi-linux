#!/bin/bash
# Build the Sushi Linux ISO inside an Arch container (any host with Docker).
#   iso/docker-build.sh        → out/sushi-linux-<date>-x86_64.iso
# The build happens in RAM (tmpfs), so it needs about 8 GB of free memory, not disk.
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${OUT:-$REPO/out}"
mkdir -p "$OUT"
docker run --rm --privileged \
    -v "$REPO":/repo:ro -v "$OUT":/out \
    --tmpfs /work:size=10g,exec,suid,dev --tmpfs /var/cache/pacman/pkg:size=3g,exec \
    archlinux:latest bash -euo pipefail -c '
        pacman -Syu --noconfirm --needed archiso rsync gcc git
        git config --global --add safe.directory /repo
        WORK=/work/build OUT=/out /repo/iso/build.sh
    '
ls -lh "$OUT"/*.iso
