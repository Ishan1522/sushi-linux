#!/bin/bash
# Verify each PKGBUILD's depends=() matches its role's packages.txt (no drift).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
rc=0
for role in base desktop hyprland lite server; do
    pkgfile="packages/sushi-$role/PKGBUILD"
    want="$(grep -vE '^[[:space:]]*(#|$)' "$role/packages.txt" | sort)"
    have="$(bash -c 'source "$1"; printf "%s\n" "${depends[@]}"' _ "$pkgfile" | grep -v '^sushi-' | sort)"
    if [ "$want" != "$have" ]; then
        echo "✗ $pkgfile depends= differs from $role/packages.txt:"
        diff <(echo "$want") <(echo "$have") || true
        rc=1
    fi
done
[ "$rc" -eq 0 ] && echo "package lists in sync"
exit "$rc"
