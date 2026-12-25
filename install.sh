#!/bin/bash
# Sushi Linux installer — run from the Arch live ISO as root.
#
#   git clone https://github.com/Ishan1522/sushi-linux && cd sushi-linux
#   ./install.sh
#
# Everything can be preset via environment variables (handy for unattended runs):
#   SUSHI_DISK=/dev/sda  SUSHI_HOSTNAME=sushi  SUSHI_TIMEZONE=America/Detroit
#   SUSHI_USER=ishan     SUSHI_ROLE=base|desktop|hyprland|lite|server
#   SUSHI_PASSWORD=...   SUSHI_YES=1   (skip the "type the disk path" confirmation)
#   SUSHI_WIFI_SSID=...  SUSHI_WIFI_PASS=...   join this Wi-Fi network now (if offline) and
#                        keep it saved on the installed system
#   SUSHI_SECUREBOOT=1|0 sign the bootloader and kernel with your own Secure Boot keys (UEFI only;
#                        asked when unset, defaulting to yes if Windows is found on this machine)
#   SUSHI_SPLASH=0       skip the Sushi boot splash (Plymouth) on the desktop role
#   SUSHI_FS=btrfs|ext4  root filesystem (default btrfs: snapshots + rollback)
#   SUSHI_REPO_URL=...   pacman repo to install the sushi-* packages from
#                        (default: ./repo if it exists — see `make packages`;
#                         otherwise falls back to the provisioning scripts)
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/hw.sh
source "$REPO_DIR/lib/hw.sh"
# shellcheck source=lib/secureboot.sh
source "$REPO_DIR/lib/secureboot.sh"

DISK="${SUSHI_DISK:-}"
TARGET_HOSTNAME="${SUSHI_HOSTNAME:-}"
TIMEZONE="${SUSHI_TIMEZONE:-}"
USER_NAME="${SUSHI_USER:-}"
ROLE="${SUSHI_ROLE:-}"
PACKAGED=0
FS="${SUSHI_FS:-}"
SECUREBOOT="${SUSHI_SECUREBOOT:-}"
SB_ENROLLED=0
WIFI_SSID="${SUSHI_WIFI_SSID:-}"
WIFI_PASS="${SUSHI_WIFI_PASS:-}"
USER_PASSWORD="${SUSHI_PASSWORD:-}"

die() { echo "✗ $*" >&2; exit 1; }
step() { echo "→ $*"; }
warn() { echo "⚠ $*" >&2; }

# ---------- preflight ----------

preflight() {
    [ "$(id -u)" -eq 0 ] || die "run as root"
    for cmd in parted pacstrap genfstab arch-chroot lsblk mkfs.ext4 wipefs; do
        command -v "$cmd" >/dev/null || die "missing '$cmd' — run this from the Arch live ISO"
    done
    FIRMWARE="$(hw_firmware)"
    echo ""
    hw_summary   # also sets REC_ROLE / REC_REASON
    echo ""
    online || connect_wifi
    online || die "no network — plug in Ethernet, or set SUSHI_WIFI_SSID / SUSHI_WIFI_PASS"
}

# ---------- network ----------

online() { ping -c1 -W3 archlinux.org >/dev/null 2>&1; }

# Join a Wi-Fi network from the live ISO (asks for the name and password if not preset).
connect_wifi() {
    local dev="" d i
    for d in /sys/class/net/*/wireless; do
        [ -d "$d" ] && { dev="$(basename "$(dirname "$d")")"; break; }
    done
    [ -n "$dev" ] || return 0
    command -v iwctl >/dev/null || return 0
    echo "No network yet. Wi-Fi adapter found: $dev"
    if [ -z "$WIFI_SSID" ]; then
        iwctl station "$dev" scan >/dev/null 2>&1 || true
        sleep 2
        echo "Networks in range:"
        iwctl station "$dev" get-networks 2>/dev/null | sed 's/\x1b\[[0-9;]*m//g' | sed -n '5,20p' | sed 's/^ *> */  /'
        read -rp "Wi-Fi name (blank to skip): " WIFI_SSID
        [ -n "$WIFI_SSID" ] || return 0
        read -rsp "Wi-Fi password (blank if open): " WIFI_PASS; echo
    fi
    step "connecting to '$WIFI_SSID'"
    if [ -n "$WIFI_PASS" ]; then
        iwctl --passphrase "$WIFI_PASS" station "$dev" connect "$WIFI_SSID" || true
    else
        iwctl station "$dev" connect "$WIFI_SSID" || true
    fi
    for i in $(seq 20); do online && { echo "✓ online"; return 0; }; sleep 1; done
    echo "✗ could not get online with that Wi-Fi (wrong password?)" >&2
    WIFI_SSID=""; WIFI_PASS=""
}

# Offer to remember a Wi-Fi network on the installed system, so it joins on first boot.
ask_wifi_for_target() {
    [ -n "$WIFI_SSID" ] && return 0
    hw_has_wifi || return 0
    read -rp "Wi-Fi name to save for the new system (blank to skip): " WIFI_SSID
    [ -n "$WIFI_SSID" ] || return 0
    read -rsp "Wi-Fi password (blank if open): " WIFI_PASS; echo
}

# Write a NetworkManager profile into the new system.
save_wifi() {
    [ -n "$WIFI_SSID" ] || return 0
    case "$WIFI_SSID$WIFI_PASS" in *$'\n'*) warn "not saving Wi-Fi: newline in name or password"; return 0 ;; esac
    step "saving Wi-Fi '$WIFI_SSID' for the new system"
    local f="/mnt/etc/NetworkManager/system-connections/sushi-wifi.nmconnection"
    install -dm755 "$(dirname "$f")"
    {
        printf '[connection]\nid=%s\nuuid=%s\ntype=wifi\nautoconnect=true\n\n' \
            "$WIFI_SSID" "$(cat /proc/sys/kernel/random/uuid)"
        printf '[wifi]\nmode=infrastructure\nssid=%s\n\n' "$WIFI_SSID"
        if [ -n "$WIFI_PASS" ]; then
            printf '[wifi-security]\nkey-mgmt=wpa-psk\npsk=%s\n\n' "$WIFI_PASS"
        fi
        printf '[ipv4]\nmethod=auto\n\n[ipv6]\nmethod=auto\n'
    } > "$f"
    chmod 600 "$f"
}

# ---------- questions ----------

ask() { # ask VAR "prompt" "default"
    local var="$1" prompt="$2" default="$3" reply
    [ -n "${!var}" ] && return 0
    read -rp "$prompt [$default]: " reply
    printf -v "$var" '%s' "${reply:-$default}"
}

live_disk() {
    local src
    src="$(findmnt -no SOURCE /run/archiso/bootmnt 2>/dev/null || true)"
    if [ -n "$src" ]; then lsblk -no PKNAME "$src" 2>/dev/null | head -n1; fi
}

pick_disk() {
    [ -n "$DISK" ] && return 0
    local live names=() labels=() name i
    live="$(live_disk)"
    while read -r name; do
        [ "$name" = "$live" ] && continue
        names+=("/dev/$name")
        labels+=("/dev/$name  $(lsblk -dno SIZE,MODEL "/dev/$name" | xargs)")
    done < <(lsblk -dno NAME -e 7,11)
    [ "${#names[@]}" -gt 0 ] || die "no installable disks found"
    echo "Available disks:"
    for i in "${!names[@]}"; do echo "  $((i + 1))) ${labels[$i]}"; done
    read -rp "Install to which disk? (number or path, e.g. 1 or ${names[0]}): " i
    if [[ "$i" =~ ^[0-9]+$ ]] && [ "$i" -ge 1 ] && [ "$i" -le "${#names[@]}" ]; then
        DISK="${names[$((i - 1))]}"
    else
        local n
        for n in "${names[@]}"; do
            [ "$n" = "$i" ] && DISK="$n"
        done
        [ -n "$DISK" ] || die "invalid choice: $i"
    fi
}

confirm_disk() {
    [ -b "$DISK" ] || die "$DISK is not a block device"
    local live
    live="$(live_disk)"
    [ -z "$live" ] || [ "$DISK" != "/dev/$live" ] || die "$DISK is the live installer medium"
    echo ""
    echo "This will COMPLETELY ERASE $DISK. All data will be lost."
    hw_disk_report "$DISK"
    [ "${SUSHI_YES:-}" = 1 ] && return 0
    local confirm
    read -rp "Type the disk path exactly ($DISK) to confirm: " confirm
    [ "$confirm" = "$DISK" ] || die "confirmation did not match — aborting"
}

get_password() {
    [ -n "$USER_PASSWORD" ] && return 0
    local confirm
    read -rsp "Password for $USER_NAME (also used for sudo): " USER_PASSWORD; echo
    read -rsp "Confirm password: " confirm; echo
    [ -n "$USER_PASSWORD" ] || die "empty password"
    [ "$USER_PASSWORD" = "$confirm" ] || die "passwords did not match"
}

# Secure Boot is opt-in. Windows machines normally ship with it on, so default to yes there.
ask_secureboot() {
    if [ "$FIRMWARE" != uefi ]; then SECUREBOOT=0; return 0; fi
    local def=n reply others
    if [ -z "$SECUREBOOT" ]; then
        if hw_has_windows; then
            def=y
            echo "Windows was found on this machine, so Secure Boot is probably enabled in its firmware."
        fi
        echo "Secure Boot: Sushi can sign its bootloader and kernel with keys generated on this machine,"
        echo "so the PC keeps booting with Secure Boot on. (This live USB itself is unsigned, so Secure"
        echo "Boot must be off while installing; the keys are enrolled afterwards.)"
        read -rp "Set up Secure Boot? (y/n) [$def]: " reply
        reply="${reply:-$def}"
        case "${reply,,}" in y|yes|1) SECUREBOOT=1 ;; *) SECUREBOOT=0 ;; esac
    fi
    [ "$SECUREBOOT" = 1 ] || return 0
    # Windows on another disk will ask for its BitLocker recovery key when the keys change.
    others="$(hw_windows_parts | grep -v "^$DISK" || true)"
    if [ -n "$others" ]; then
        echo "  note: Windows is also on another disk ($(echo "$others" | head -n1))."
        echo "        Changing Secure Boot keys can make it ask for its BitLocker recovery key."
        echo "        Have that key ready before you enrol the keys."
    fi
}

gather_config() {
    pick_disk
    ask TARGET_HOSTNAME "Hostname" "sushi"
    ask TIMEZONE "Timezone" "$(timedatectl show -p Timezone --value 2>/dev/null || echo UTC)"
    ask USER_NAME "Username" "sushi"
    ask FS "Filesystem (btrfs = snapshots + rollback, ext4 = plain)" "btrfs"
    case "$FS" in btrfs|ext4) ;; *) die "filesystem must be btrfs or ext4" ;; esac
    ask ROLE "Role (base/desktop/hyprland/lite/server)" "$REC_ROLE"
    if [ "$ROLE" != "$REC_ROLE" ] && { [ "$ROLE" = desktop ] || [ "$ROLE" = hyprland ]; } && [ "$REC_ROLE" = lite ]; then
        echo "  note: this hardware looks better suited to 'lite' ($REC_REASON)."
        echo "        continuing with '$ROLE' — switch later with: sushi apply lite"
    fi
    [ -f "$REPO_DIR/$ROLE/provision.sh" ] || die "unknown role '$ROLE'"
    ask_secureboot
    [[ "$USER_NAME" =~ ^[a-z_][a-z0-9_-]*$ ]] || die "invalid username '$USER_NAME'"
    [ -f "/usr/share/zoneinfo/$TIMEZONE" ] || die "unknown timezone '$TIMEZONE'"
    ask_wifi_for_target
    get_password
    confirm_disk
}

# ---------- disk ----------

part() { # part N → /dev/sda1, /dev/nvme0n1p1, /dev/mmcblk0p1 ...
    if [[ "$DISK" =~ [0-9]$ ]]; then echo "${DISK}p$1"; else echo "${DISK}$1"; fi
}

partition_disk() {
    step "partitioning $DISK ($FIRMWARE)"
    umount -R /mnt 2>/dev/null || true
    swapoff -a 2>/dev/null || true
    wipefs -af "$DISK"
    parted -s "$DISK" mklabel gpt
    if [ "$FIRMWARE" = uefi ]; then
        parted -s "$DISK" mkpart ESP fat32 1MiB 1025MiB
        parted -s "$DISK" set 1 esp on
        parted -s "$DISK" mkpart root "$FS" 1025MiB 100%
    else
        # GRUB on a GPT disk under legacy BIOS needs a bios_grub partition
        parted -s "$DISK" mkpart biosboot 1MiB 3MiB
        parted -s "$DISK" set 1 bios_grub on
        parted -s "$DISK" mkpart root "$FS" 3MiB 100%
    fi
    partprobe "$DISK" 2>/dev/null || true
    udevadm settle
    # Repartitioning a disk that had an install puts the new partitions at the same offsets,
    # so the old filesystem's signature is still there inside them (an old ext4 made the kernel
    # mount "the new Btrfs" as ext4). Clear the start of every partition, not just the disk.
    wipefs -af "$(part 1)" "$(part 2)"
    dd if=/dev/zero of="$(part 2)" bs=1M count=16 conv=fsync status=none
    udevadm settle
}

format_and_mount() {
    step "formatting and mounting ($FS)"
    local root_part opts
    root_part="$(part 2)"
    if [ "$FS" = btrfs ]; then
        mkfs.btrfs -f -L sushi-root "$root_part"
        udevadm settle
        mount -t btrfs "$root_part" /mnt
        # flat layout: / and /home are separate subvolumes, snapshots live beside them,
        # so a rollback can swap @ without touching your files or the snapshot list
        btrfs subvolume create /mnt/@
        btrfs subvolume create /mnt/@home
        btrfs subvolume create /mnt/@snapshots
        umount /mnt
        opts="noatime,compress=zstd"
        mount -t btrfs -o "$opts,subvol=@" "$root_part" /mnt
        mount -t btrfs --mkdir -o "$opts,subvol=@home" "$root_part" /mnt/home
        mount -t btrfs --mkdir -o "$opts,subvol=@snapshots" "$root_part" /mnt/.snapshots
    else
        mkfs.ext4 -F -L sushi-root "$root_part"
        mount "$root_part" /mnt
    fi
    if [ "$FIRMWARE" = uefi ]; then
        mkfs.fat -F32 -n SUSHI-ESP "$(part 1)"
        # the ESP goes on /efi so /boot (kernel + initramfs) stays inside the root
        # filesystem and is snapshotted together with the system
        mount --mkdir "$(part 1)" /mnt/efi
    fi
}

# ---------- system ----------

run_pacstrap() {
    step "pacstrap (this takes a few minutes)"
    local pkgs=(base linux linux-firmware networkmanager sudo vim git zsh stow grub base-devel)
    [ "$FIRMWARE" = uefi ] && pkgs+=(efibootmgr)
    [ "$FS" = btrfs ] && pkgs+=(btrfs-progs)
    local ucode
    ucode="$(hw_ucode_pkg)"
    [ -n "$ucode" ] && pkgs+=("$ucode")
    pacstrap -K /mnt "${pkgs[@]}"
    genfstab -U /mnt >> /mnt/etc/fstab
}

configure_system() {
    step "configuring system"
    arch-chroot /mnt env TZ_NAME="$TIMEZONE" HOST_NAME="$TARGET_HOSTNAME" USER_NAME="$USER_NAME" bash -s <<'CHROOT_EOF'
set -euo pipefail
ln -sf "/usr/share/zoneinfo/$TZ_NAME" /etc/localtime
hwclock --systohc
sed -i 's/^#en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' /etc/locale.gen
locale-gen
echo "LANG=en_US.UTF-8" > /etc/locale.conf
echo "$HOST_NAME" > /etc/hostname

useradd -m -G wheel -s /usr/bin/zsh "$USER_NAME"
echo '%wheel ALL=(ALL:ALL) ALL' > /etc/sudoers.d/10-wheel
chmod 440 /etc/sudoers.d/10-wheel
passwd -l root >/dev/null   # root login is locked; use sudo
CHROOT_EOF
    # the password goes over stdin, never onto disk or the command line
    printf '%s:%s\n' "$USER_NAME" "$USER_PASSWORD" | arch-chroot /mnt chpasswd
}

install_repo() {
    step "copying Sushi Linux into /opt/sushi-linux"
    mkdir -p /mnt/opt
    rm -rf /mnt/opt/sushi-linux
    cp -a "$REPO_DIR" /mnt/opt/sushi-linux
}

# Decide where sushi-* packages come from. Sets REPO_SERVER (empty = use scripts only).
choose_repo() {
    REPO_SERVER=""
    if [ -n "${SUSHI_REPO_URL:-}" ]; then
        REPO_SERVER="$SUSHI_REPO_URL"
    elif [ -f "$REPO_DIR/repo/sushi.db.tar.zst" ]; then
        # repo/ was copied along with the rest of the tree by install_repo
        REPO_SERVER="file:///opt/sushi-linux/repo"
    fi
}

install_sushi_packages() {
    choose_repo
    if [ -z "$REPO_SERVER" ]; then
        echo "  (no Sushi package repo found; using provisioning scripts only)"
        return 0
    fi
    step "installing Sushi packages from $REPO_SERVER"
    # [sushi] goes ABOVE [core] so our packages win on conflicts
    sed -i "/^\[core\]/i [sushi]\nSigLevel = Optional TrustAll\nServer = $REPO_SERVER\n" /mnt/etc/pacman.conf
    local pkgs=(sushi-base)
    [ "$ROLE" != base ] && pkgs+=("sushi-$ROLE")
    arch-chroot /mnt pacman -Sy --noconfirm --needed "${pkgs[@]}"
    PACKAGED=1
}

provision() {
    # PACKAGED=1 tells the scripts the packages already did branding, the CLI and dotfiles
    step "provisioning: base"
    arch-chroot /mnt env SUSHI_USER="$USER_NAME" SUSHI_PACKAGED="$PACKAGED" /opt/sushi-linux/base/provision.sh
    if [ "$ROLE" != base ]; then
        step "provisioning: $ROLE"
        arch-chroot /mnt env SUSHI_USER="$USER_NAME" SUSHI_PACKAGED="$PACKAGED" "/opt/sushi-linux/$ROLE/provision.sh"
    fi
}

# Secure Boot, part 1: keys and a signed kernel. Runs before the first snapshot so the keys
# are part of every restore point. If anything fails the install carries on without it.
setup_secureboot_keys() {
    [ "$SECUREBOOT" = 1 ] || return 0
    step "Secure Boot: creating signing keys (sbctl)"
    if ! arch-chroot /mnt bash -s <<'SB_EOF'
set -euo pipefail
pacman -S --needed --noconfirm sbctl
sbctl --disable-landlock create-keys
sbctl --disable-landlock sign -s /boot/vmlinuz-linux
SB_EOF
    then
        warn "Secure Boot setup failed; continuing without it (set it up later with: sushi secureboot)"
        SECUREBOOT=0
    fi
}

# Secure Boot, part 2 (after GRUB is installed): sign it, and enrol the keys if the firmware
# is in setup mode. Without that, the user has to put the firmware in setup mode first.
setup_secureboot_sign() {
    [ "$SECUREBOOT" = 1 ] || return 0
    step "Secure Boot: signing the bootloader"
    local f
    for f in /efi/EFI/BOOT/BOOTX64.EFI /efi/EFI/Sushi/grubx64.efi; do
        [ -f "/mnt$f" ] || continue
        arch-chroot /mnt sbctl --disable-landlock sign -s "$f" || { warn "could not sign $f"; SECUREBOOT=0; }
    done
    [ "$SECUREBOOT" = 1 ] || return 0
    if [ "$(hw_setup_mode)" = yes ]; then
        step "Secure Boot: firmware is in setup mode, enrolling the keys (with Microsoft's, so option ROMs keep working)"
        if arch-chroot /mnt sbctl --disable-landlock enroll-keys --microsoft; then SB_ENROLLED=1
        else warn "could not enrol the keys; do it later with: sudo sushi secureboot enroll"; fi
    fi
}

# Btrfs only: snapshots before/after every pacman transaction (snap-pac), snapshots in
# the GRUB menu (grub-btrfs), and an initramfs hook so a snapshot can be booted.
setup_snapshots() {
    [ "$FS" = btrfs ] || return 0
    step "setting up snapshots (snapper + grub-btrfs)"
    arch-chroot /mnt pacman -S --needed --noconfirm snapper snap-pac grub-btrfs inotify-tools
    arch-chroot /mnt env USER_NAME="$USER_NAME" bash -s <<'SNAP_EOF'
set -euo pipefail
# snapper config written by hand: `snapper create-config` wants a D-Bus daemon,
# and /.snapshots is already its own subvolume (@snapshots)
chmod 750 /.snapshots
install -Dm644 /usr/share/snapper/config-templates/default /etc/snapper/configs/root
sed -i \
    -e 's|^SUBVOLUME=.*|SUBVOLUME="/"|' \
    -e 's|^FSTYPE=.*|FSTYPE="btrfs"|' \
    -e "s|^ALLOW_USERS=.*|ALLOW_USERS=\"$USER_NAME\"|" \
    -e 's|^SYNC_ACL=.*|SYNC_ACL="yes"|' \
    -e 's|^TIMELINE_CREATE=.*|TIMELINE_CREATE="no"|' \
    -e 's|^NUMBER_LIMIT=.*|NUMBER_LIMIT="10"|' \
    -e 's|^NUMBER_LIMIT_IMPORTANT=.*|NUMBER_LIMIT_IMPORTANT="5"|' \
    /etc/snapper/configs/root
sed -i 's|^SNAPPER_CONFIGS=.*|SNAPPER_CONFIGS="root"|' /etc/conf.d/snapper
systemctl enable grub-btrfsd.service snapper-cleanup.timer
# Booting a snapshot read-only needs grub-btrfs's overlay hook, which only works with the
# classic (udev/busybox) initramfs, not Arch's newer systemd-based default. btrfs is added
# explicitly so the image does not depend on what the live system had loaded.
sed -i 's/^#\?MODULES=.*/MODULES=(btrfs)/' /etc/mkinitcpio.conf
sed -i 's/^HOOKS=.*/HOOKS=(base udev autodetect microcode modconf kms keyboard keymap consolefont block filesystems fsck grub-btrfs-overlayfs)/' /etc/mkinitcpio.conf
grep -q '^HOOKS=.*grub-btrfs-overlayfs' /etc/mkinitcpio.conf
mkinitcpio -P
SNAP_EOF
    # first restore point: the fresh install itself
    arch-chroot /mnt snapper --no-dbus -c root create -d "fresh install" || warn "could not create the first snapshot"
}

# Boot splash (Plymouth) for the desktop role. Guarded: the hook is added, the initramfs is
# rebuilt and checked, and if the image does not actually contain plymouth the old hooks are
# restored and `splash` is not put on the kernel command line. SUSHI_SPLASH=0 skips it.
setup_splash() {
    [ "${SUSHI_SPLASH:-1}" = 0 ] && return 0
    [ "$ROLE" = desktop ] || return 0
    [ -d /mnt/usr/share/plymouth/themes/sushi-neon ] || { warn "Sushi boot splash not installed; skipping"; return 0; }
    step "setting up the boot splash"
    if arch-chroot /mnt bash -s <<'SPLASH_EOF'
set -euo pipefail
pacman -S --needed --noconfirm plymouth
cp /etc/mkinitcpio.conf /etc/mkinitcpio.conf.pre-splash
if grep -q '^HOOKS=.* systemd ' /etc/mkinitcpio.conf; then
    sed -i '/^HOOKS=/ s/ systemd / systemd plymouth /' /etc/mkinitcpio.conf
else
    sed -i '/^HOOKS=/ s/ udev / udev plymouth /' /etc/mkinitcpio.conf
fi
grep -q '^HOOKS=.* plymouth ' /etc/mkinitcpio.conf
plymouth-set-default-theme sushi-neon
mkinitcpio -P
for img in /boot/initramfs-*.img; do
    case "$img" in *fallback*) continue ;; esac
    lsinitcpio "$img" | grep -q 'plymouth' || exit 1
done
sed -i '/^GRUB_CMDLINE_LINUX_DEFAULT=/ { /splash/! s/"$/ splash"/ }' /etc/default/grub
SPLASH_EOF
    then
        :
    else
        warn "boot splash setup failed; restoring the plain boot (the system itself is fine)"
        arch-chroot /mnt bash -c '[ -f /etc/mkinitcpio.conf.pre-splash ] && cp /etc/mkinitcpio.conf.pre-splash /etc/mkinitcpio.conf; mkinitcpio -P' || warn "could not rebuild the initramfs"
    fi
}

install_bootloader() {
    step "installing GRUB ($FIRMWARE)"
    if [ "$FIRMWARE" = uefi ]; then
        local sb=()
        [ "$SECUREBOOT" = 1 ] && sb=(--modules="$GRUB_SB_MODULES" --disable-shim-lock)
        arch-chroot /mnt grub-install --target=x86_64-efi --efi-directory=/efi \
            --bootloader-id=Sushi --removable "${sb[@]}"
        # also register a named NVRAM entry; harmless if the firmware won't take it
        arch-chroot /mnt grub-install --target=x86_64-efi --efi-directory=/efi \
            --bootloader-id=Sushi "${sb[@]}" || echo "  (NVRAM entry skipped; the removable fallback will boot)"
        setup_secureboot_sign
    else
        arch-chroot /mnt grub-install --target=i386-pc "$DISK"
    fi
    arch-chroot /mnt grub-mkconfig -o /boot/grub/grub.cfg
}

cleanup() {
    step "unmounting"
    umount -R /mnt
    echo ""
    echo "✓ Sushi Linux installed — remove the install medium and reboot."
    echo "  log in as '$USER_NAME'; try 'sushi info'"
    if [ "$SECUREBOOT" = 1 ]; then
        echo ""
        if [ "$SB_ENROLLED" = 1 ]; then
            echo "  Secure Boot: your keys are enrolled. Reboot into the firmware setup and turn Secure Boot ON."
        else
            echo "  Secure Boot: the bootloader and kernel are signed, but your keys are not enrolled yet,"
            echo "  because the firmware is not in setup mode. To finish:"
            echo "    1. Reboot into the firmware setup and clear the Secure Boot keys"
            echo "       (often called 'Reset to Setup Mode', 'Erase all keys' or 'Delete PK'). Leave Secure Boot off."
            echo "    2. Boot Sushi and run:  sudo sushi secureboot enroll"
            echo "    3. Reboot into the firmware setup and turn Secure Boot ON."
        fi
    fi
}

main() {
    preflight
    gather_config
    partition_disk
    format_and_mount
    run_pacstrap
    install_repo
    install_sushi_packages   # before configure_system, so the new user gets /etc/skel
    configure_system
    save_wifi
    provision
    setup_secureboot_keys
    setup_snapshots
    setup_splash
    install_bootloader
    cleanup
}

main "$@"
