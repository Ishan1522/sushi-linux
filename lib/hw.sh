# shellcheck shell=bash
# Hardware detection for Sushi Linux. Source this; don't run it.
# Every function is read-only and works without root. It reads /sys and
# /proc directly, so it works on the live ISO and inside the installer chroot.

hw_firmware() {
    if [ -d /sys/firmware/efi ]; then echo uefi; else echo bios; fi
}

# ---------- CPU / RAM ----------

hw_cpu_vendor() {
    case "$(awk -F': *' '/^vendor_id/ {print $2; exit}' /proc/cpuinfo 2>/dev/null)" in
        GenuineIntel) echo intel ;;
        AuthenticAMD) echo amd ;;
        *) echo other ;;
    esac
}

hw_cpu_model() {
    awk -F': *' '/^model name/ {print $2; exit}' /proc/cpuinfo 2>/dev/null
}

hw_ucode_pkg() {
    case "$(hw_cpu_vendor)" in
        intel) echo intel-ucode ;;
        amd) echo amd-ucode ;;
    esac
}

hw_ram_mb() {
    awk '/^MemTotal:/ {print int($2 / 1024)}' /proc/meminfo 2>/dev/null
}

# ---------- machine type ----------

# prints the hypervisor (kvm, vmware, oracle, ...) or "none"
hw_virt() {
    local v
    v="$(systemd-detect-virt --vm 2>/dev/null || true)"
    echo "${v:-none}"
}

hw_is_vm() {
    [ "$(hw_virt)" != none ]
}

hw_is_laptop() {
    hw_is_vm && return 1
    compgen -G '/sys/class/power_supply/BAT*' >/dev/null && return 0
    # SMBIOS chassis types: 8/9/10 portable/laptop/notebook, 11 handheld, 14 sub-notebook, 30-32 tablet/convertible/detachable
    case "$(cat /sys/class/dmi/id/chassis_type 2>/dev/null)" in
        8|9|10|11|14|30|31|32) return 0 ;;
    esac
    return 1
}

hw_machine_kind() {
    if hw_is_vm; then echo "virtual machine ($(hw_virt))"
    elif hw_is_laptop; then echo laptop
    else echo desktop
    fi
}

# True if ttyS0 is a real UART (QEMU/Proxmox "serial0"). type 0 = no port present.
hw_has_serial_console() {
    local t
    t="$(cat /sys/class/tty/ttyS0/type 2>/dev/null)" || return 1
    [ -n "$t" ] && [ "$t" != 0 ]
}

hw_has_wifi() {
    compgen -G '/sys/class/net/*/wireless' >/dev/null
}

# ---------- GPU ----------

# One line per GPU: "<vendor-hex> <device-hex>" (lowercase, no 0x)
hw_gpus() {
    local d class vendor device
    for d in /sys/bus/pci/devices/*; do
        [ -r "$d/class" ] || continue
        read -r class < "$d/class" || continue
        case "$class" in
            0x03*)
                read -r vendor < "$d/vendor" || continue
                read -r device < "$d/device" || continue
                printf '%s %s\n' "${vendor#0x}" "${device#0x}"
                ;;
        esac
    done
}

# hw_gpu_classify <vendor-hex> <device-hex>  →  modern | old | nvidia | virtual | unknown
#   old     = predates OpenGL ES 3.0 (Hyprland needs it)
#   virtual = emulated/paravirtual GPU; Hyprland needs working 3D acceleration there
# PCI-ID ranges are a heuristic, not a database — `sushi doctor` is the backstop.
hw_gpu_classify() {
    local v="${1,,}" n
    n=$((16#${2,,}))
    case "$v" in
        8086)
            # Intel: Sandy Bridge and older (< Ivy Bridge 0x0150), gen2-4 (0x2xxx),
            # i830-era (0x35xx) and Pineview (0xa0xx) only do GL/GLES 2.
            if [ "$n" -lt $((16#0150)) ] \
               || { [ "$n" -ge $((16#2000)) ] && [ "$n" -lt $((16#3000)) ]; } \
               || { [ "$n" -ge $((16#3500)) ] && [ "$n" -lt $((16#3600)) ]; } \
               || { [ "$n" -ge $((16#a000)) ] && [ "$n" -lt $((16#a100)) ]; }; then
                echo old
            else
                echo modern
            fi
            ;;
        1002)
            # AMD/ATI: R100-R400 (0x4xxx-0x5xxx) and R500 (0x71xx-0x72xx) are pre-TeraScale.
            if { [ "$n" -ge $((16#4000)) ] && [ "$n" -lt $((16#6000)) ]; } \
               || { [ "$n" -ge $((16#7100)) ] && [ "$n" -lt $((16#7300)) ]; }; then
                echo old
            else
                echo modern
            fi
            ;;
        10de) echo nvidia ;;
        # virtio, bochs/std-VGA, red hat qxl, vmware svga, virtualbox, hyper-v, parallels
        1af4|1234|1b36|15ad|80ee|1414|1ab8) echo virtual ;;
        *) echo unknown ;;
    esac
}

hw_gpu_rank() {
    case "$1" in
        modern) echo 5 ;;
        nvidia) echo 4 ;;
        virtual) echo 3 ;;
        old) echo 2 ;;
        *) echo 1 ;;
    esac
}

# Best GPU in the machine: prints "<class> <vendor> <device>", or "none"
hw_gpu_best() {
    local v d c rank best_rank=0 best=""
    while read -r v d; do
        [ -n "$v" ] || continue
        c="$(hw_gpu_classify "$v" "$d")"
        rank="$(hw_gpu_rank "$c")"
        if [ "$rank" -gt "$best_rank" ]; then
            best_rank="$rank"
            best="$c $v $d"
        fi
    done < <(hw_gpus)
    echo "${best:-none}"
}

hw_gpu_label() {
    local best name
    best="$(hw_gpu_best)"
    [ "$best" = none ] && { echo "none detected"; return; }
    name=""
    if command -v lspci >/dev/null 2>&1; then
        name="$(lspci -nn 2>/dev/null | grep -Ei 'vga|3d controller|display controller' | head -n1 | sed 's/^[^ ]* //; s/^[^:]*: //')"
    fi
    if [ -n "$name" ]; then
        echo "$name  [$(echo "$best" | awk '{print $1}')]"
    else
        echo "$(echo "$best" | awk '{print $2 ":" $3}')  [$(echo "$best" | awk '{print $1}')]"
    fi
}

# ---------- disks ----------

hw_disk_kind() {
    local n="${1#/dev/}" rot
    case "$n" in nvme*) echo NVMe; return ;; esac
    if hw_is_vm; then echo "virtual disk"; return; fi
    rot="$(cat "/sys/block/$n/queue/rotational" 2>/dev/null || echo 1)"
    if [ "$rot" = 0 ]; then echo SSD; else echo HDD; fi
}

# Show what is on a disk, with warnings about anything that looks worth keeping.
hw_disk_report() {
    local disk="$1" fstypes
    echo "Currently on $disk  ($(hw_disk_kind "$disk")):"
    lsblk -o NAME,SIZE,FSTYPE,LABEL "$disk" | sed 's/^/  /'
    fstypes="$(lsblk -nlo FSTYPE "$disk" 2>/dev/null | sort -u | tr '\n' ' ')"
    case "$fstypes" in
        *ntfs*|*BitLocker*) echo "  !! contains NTFS/BitLocker — probably a Windows install" ;;
    esac
    case "$fstypes" in
        *ext4*|*btrfs*|*xfs*|*f2fs*|*crypto_LUKS*) echo "  !! contains an existing Linux install or data" ;;
    esac
    if [ -z "$(echo "$fstypes" | tr -d ' ')" ]; then
        echo "  (no filesystems found — the disk looks empty)"
    fi
}

# ---------- recommendations ----------

# Sets REC_ROLE and REC_REASON.
hw_recommend() {
    local ram gpu_class
    ram="$(hw_ram_mb)"
    gpu_class="$(hw_gpu_best | awk '{print $1}')"
    if [ "$ram" -lt 3000 ]; then
        REC_ROLE=lite
        REC_REASON="only ${ram} MB of RAM; Hyprland wants about 4 GB"
        return 0
    fi
    case "$gpu_class" in
        modern)  REC_ROLE=desktop; REC_REASON="GPU looks recent enough for Hyprland" ;;
        nvidia)  REC_ROLE=desktop; REC_REASON="NVIDIA GPU: works via nouveau, the proprietary driver needs manual setup" ;;
        old)     REC_ROLE=lite;    REC_REASON="old GPU without OpenGL ES 3.0, which Hyprland requires" ;;
        virtual) REC_ROLE=lite;    REC_REASON="virtual GPU: Hyprland needs working 3D acceleration, XFCE doesn't" ;;
        none)    REC_ROLE=lite;    REC_REASON="no GPU detected" ;;
        *)       REC_ROLE=lite;    REC_REASON="unrecognised GPU; XFCE is the safe choice" ;;
    esac
}

# Extra packages this hardware wants, one per line.
hw_extra_packages() {
    case "$(hw_virt)" in
        kvm|qemu) echo qemu-guest-agent ;;
        vmware) echo open-vm-tools ;;
        oracle) echo virtualbox-guest-utils ;;
    esac
    if hw_is_laptop; then echo power-profiles-daemon; fi
    if hw_has_wifi; then echo wpa_supplicant; fi
}

# Services to enable for the packages above, one per line.
hw_extra_services() {
    case "$(hw_virt)" in
        vmware) echo vmtoolsd ;;
        oracle) echo vboxservice ;;
    esac
    if hw_is_laptop; then echo power-profiles-daemon; fi
    # a login on the VM's serial port: gives Proxmox's xterm.js console (with copy/paste)
    if hw_is_vm && hw_has_serial_console; then echo serial-getty@ttyS0; fi
}

# full | light: how much eye candy (blur, shadows, animations) the hardware can afford.
hw_perf_tier() {
    local c ram
    c="$(hw_gpu_best | awk '{print $1}')"
    ram="$(hw_ram_mb)"
    case "$c" in
        modern|nvidia) if [ "$ram" -ge 6000 ]; then echo full; else echo light; fi ;;
        *) echo light ;;
    esac
}

hw_summary() {
    local ram_mb net=ethernet
    ram_mb="$(hw_ram_mb)"
    hw_has_wifi && net="ethernet, wifi"
    hw_recommend
    echo "===== Hardware ====="
    echo "Machine:      $(hw_machine_kind)"
    echo "Firmware:     $(hw_firmware | tr '[:lower:]' '[:upper:]')"
    echo "CPU:          $(hw_cpu_model)"
    printf 'RAM:          %s MB\n' "$ram_mb"
    echo "GPU:          $(hw_gpu_label)"
    echo "Network:      $net"
    echo "Recommended:  $REC_ROLE role ($REC_REASON)"
    echo "===================="
}
