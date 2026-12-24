#!/bin/bash
# Build the Sushi Linux live ISO. Run as root on an Arch host with `archiso` installed.
#   sudo iso/build.sh        → out/sushi-linux-<date>-x86_64.iso
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RELENG=/usr/share/archiso/configs/releng
WORK="${WORK:-$REPO/iso/work}"
OUT="${OUT:-$REPO/out}"

[ "$(id -u)" -eq 0 ] || { echo "run as root" >&2; exit 1; }
[ -d "$RELENG" ] || { echo "archiso not installed (pacman -S archiso)" >&2; exit 1; }

rm -rf "$WORK"
mkdir -p "$WORK" "$OUT"
cp -r "$RELENG" "$WORK/profile"
P="$WORK/profile"

# identity
sed -i \
    -e 's/^iso_name=.*/iso_name="sushi-linux"/' \
    -e 's/^iso_label=.*/iso_label="SUSHI_$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y%m)"/' \
    -e 's/^iso_publisher=.*/iso_publisher="Sushi Linux <https:\/\/github.com\/Ishan1522\/sushi-linux>"/' \
    -e 's/^iso_application=.*/iso_application="Sushi Linux Live\/Installer"/' \
    "$P/profiledef.sh"

# boot menus: rename Arch -> Sushi everywhere the menus mention it, and recolour
grep -rlI 'Arch Linux' "$P/syslinux" "$P/grub" "$P/efiboot" 2>/dev/null \
    | xargs -r sed -i 's/Arch Linux/Sushi Linux/g'
# GRUB (menu colours may be set after the entries; GRUB draws the menu afterwards)
cat >> "$P/grub/grub.cfg" <<'GRUB_THEME_EOF'

# --- Sushi Linux theme ---
set menu_color_normal=light-gray/black
set menu_color_highlight=black/light-red
set color_normal=light-gray/black
set color_highlight=black/light-red
GRUB_THEME_EOF
# syslinux (BIOS): salmon title + highlight
cat >> "$P/syslinux/archiso_head.cfg" <<'SYSLINUX_THEME_EOF'

MENU COLOR border       30;41   #00000000 #00000000 none
MENU COLOR title        1;31;40 #ff8c69   #00000000 none
MENU COLOR sel          7;37;41 #0d1f17   #ff8c69   all
MENU COLOR unsel        37;40   #d8d8d8   #00000000 none
MENU COLOR help         37;40   #8fbf9f   #00000000 none
MENU COLOR timeout_msg  37;40   #8fbf9f   #00000000 none
MENU COLOR timeout      1;37;40 #ff8c69   #00000000 none
MENU COLOR tabmsg       31;40   #8fbf9f   #00000000 none
SYSLINUX_THEME_EOF

# packages
grep -vE '^[[:space:]]*(#|$)' "$REPO/iso/packages.extra" >> "$P/packages.x86_64"

# overlay (motd, sushi-install wrapper), keeping releng's own .zlogin hooks
cp -r "$REPO/iso/overlay/airootfs/." "$P/airootfs/"
cat "$P/airootfs/root/.zlogin.sushi" >> "$P/airootfs/root/.zlogin"
rm "$P/airootfs/root/.zlogin.sushi"

# rebrand the live system: systemd prints "Welcome to <PRETTY_NAME>!" at boot, the prompt
# shows the hostname, and the BIOS menu has its own background image
rm -f "$P/airootfs/etc/os-release"
install -Dm644 "$REPO/base/etc/os-release" "$P/airootfs/etc/os-release"
install -Dm644 "$REPO/base/etc/issue" "$P/airootfs/etc/issue"
echo sushi > "$P/airootfs/etc/hostname"
install -Dm644 "$REPO/iso/splash.png" "$P/syslinux/splash.png"

# ship the repo itself so the installer works offline from the ISO
mkdir -p "$P/airootfs/opt"
rsync -a --exclude /.git --exclude /iso/work --exclude /out --exclude /sushi "$REPO/" "$P/airootfs/opt/sushi-linux/"

# prebuilt boot animation
if command -v cc >/dev/null; then
    cc -O2 -o "$P/airootfs/usr/local/bin/sushi-splash" "$REPO/sushi.c" -lm
else
    echo "warning: no C compiler; ISO will have no sushi-splash" >&2
fi

# executable bits: mkarchiso does not keep file modes from the overlay, so list every
# executable file of the repo (provision scripts, bin/sushi, ...) plus our two wrappers
{
    printf '%s\n' '  ["/usr/local/bin/sushi-install"]="0:0:755"' '  ["/usr/local/bin/sushi-splash"]="0:0:755"'
    ( cd "$REPO" && git ls-files -s | awk '$1 == "100755" { print $4 }' ) \
        | sed 's#.*#  ["/opt/sushi-linux/&"]="0:0:755"#'
} > "$WORK/perms.txt"
sed -i "/^file_permissions=(/r $WORK/perms.txt" "$P/profiledef.sh"

mkarchiso -v -w "$WORK/tmp" -o "$OUT" "$P"
echo "✓ ISO written to $OUT"
