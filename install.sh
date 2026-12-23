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
#   SUSHI_REPO_URL=...   pacman repo to install the sushi-* packages from
#                        (default: ./repo if it exists — see `make packages`;
#                         otherwise falls back to the provisioning scripts)
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/hw.sh
source "$REPO_DIR/lib/hw.sh"

DISK="${SUSHI_DISK:-}"
TARGET_HOSTNAME="${SUSHI_HOSTNAME:-}"
TIMEZONE="${SUSHI_TIMEZONE:-}"
USER_NAME="${SUSHI_USER:-}"
ROLE="${SUSHI_ROLE:-}"
PACKAGED=0
USER_PASSWORD="${SUSHI_PASSWORD:-}"

die() { echo "✗ $*" >&2; exit 1; }
step() { echo "→ $*"; }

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
    ping -c1 -W3 archlinux.org >/dev/null 2>&1 || die "no network — connect first (iwctl / ethernet)"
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

gather_config() {
    pick_disk
    ask TARGET_HOSTNAME "Hostname" "sushi"
    ask TIMEZONE "Timezone" "$(timedatectl show -p Timezone --value 2>/dev/null || echo UTC)"
    ask USER_NAME "Username" "sushi"
    ask ROLE "Role (base/desktop/hyprland/lite/server)" "$REC_ROLE"
    if [ "$ROLE" != "$REC_ROLE" ] && { [ "$ROLE" = desktop ] || [ "$ROLE" = hyprland ]; } && [ "$REC_ROLE" = lite ]; then
        echo "  note: this hardware looks better suited to 'lite' ($REC_REASON)."
        echo "        continuing with '$ROLE' — switch later with: sushi apply lite"
    fi
    [ -f "$REPO_DIR/$ROLE/provision.sh" ] || die "unknown role '$ROLE'"
    [[ "$USER_NAME" =~ ^[a-z_][a-z0-9_-]*$ ]] || die "invalid username '$USER_NAME'"
    [ -f "/usr/share/zoneinfo/$TIMEZONE" ] || die "unknown timezone '$TIMEZONE'"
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
        parted -s "$DISK" mkpart root ext4 1025MiB 100%
    else
        # GRUB on a GPT disk under legacy BIOS needs a bios_grub partition
        parted -s "$DISK" mkpart biosboot 1MiB 3MiB
        parted -s "$DISK" set 1 bios_grub on
        parted -s "$DISK" mkpart root ext4 3MiB 100%
    fi
    partprobe "$DISK" 2>/dev/null || true
    udevadm settle
}

format_and_mount() {
    step "formatting and mounting"
    mkfs.ext4 -F -L sushi-root "$(part 2)"
    mount "$(part 2)" /mnt
    if [ "$FIRMWARE" = uefi ]; then
        mkfs.fat -F32 -n SUSHI-ESP "$(part 1)"
        mount --mkdir "$(part 1)" /mnt/boot
    fi
}

# ---------- system ----------

run_pacstrap() {
    step "pacstrap (this takes a few minutes)"
    local pkgs=(base linux linux-firmware networkmanager sudo vim git zsh stow grub base-devel)
    [ "$FIRMWARE" = uefi ] && pkgs+=(efibootmgr)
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

install_bootloader() {
    step "installing GRUB ($FIRMWARE)"
    if [ "$FIRMWARE" = uefi ]; then
        arch-chroot /mnt grub-install --target=x86_64-efi --efi-directory=/boot \
            --bootloader-id=Sushi --removable
        # also register a named NVRAM entry; harmless if the firmware won't take it
        arch-chroot /mnt grub-install --target=x86_64-efi --efi-directory=/boot \
            --bootloader-id=Sushi || echo "  (NVRAM entry skipped; the removable fallback will boot)"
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
    provision
    install_bootloader
    cleanup
}

main "$@"
