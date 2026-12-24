# Sushi Linux changelog

Sushi Linux is Arch plus its own installer, packages, tools and look. This file
tracks what has been built, and the bugs found by actually installing it.

## Unreleased

### Built
- **Installer** (`install.sh`): UEFI and legacy BIOS, NVMe-safe partition names, disk menu
  (refuses the live USB), creates a sudo user (root locked), installs CPU microcode,
  passwords go over stdin. Everything can be preset with `SUSHI_*` environment variables.
- **Hardware detection** (`lib/hw.sh`): firmware, CPU, RAM, VM / laptop / desktop, GPU class
  from PCI IDs, disk type and contents. The installer prints a hardware summary, picks a
  sensible default role, and shows what is on a disk before wiping it.
- **Roles**: `base`, `desktop` (Hyprland), `lite` (XFCE, for old hardware), `server`
  (Docker, Tailscale, SSH, default-deny nftables firewall).
- **`sushi` CLI**: `info`, `doctor`, `apply <role>`, `update`, `self-update`, `splash`.
- **Packages** (`packages/`): `sushi-release`, `sushi-base`, `sushi-desktop`, `sushi-lite`,
  `sushi-server`, plus `build.sh` for a local pacman repo. The installer uses the repo when
  one is available and falls back to the provisioning scripts.
- **Live ISO** (`iso/`): archiso profile with the repo bundled (not yet built on an Arch host).
- **Look**: Sushi branding (`os-release`, issue, motd), themed GRUB, a maki-roll boot
  animation (`sushi.c`), zsh config and fastfetch logo. One palette (nori / rice / salmon)
  across a floating Waybar with icons, kitty, the wofi launcher, mako notifications and a
  generated gradient wallpapers (`tools/make-wallpaper.py`), and a matching SDDM login theme (`desktop/sddm-theme`, plain QtQuick,
  also used by the lite role).
- **Roles**: `desktop` is now **KDE Plasma** (taskbar, start menu, Settings, wallpaper picker,
  Wi-Fi/Bluetooth/volume applets, Discover app store with Flathub, Firefox, VS Code, Dolphin,
  Konsole), themed Sushi. The old tiling setup is the `hyprland` role. `lite` (XFCE) is the
  fallback for under 3 GB RAM or no GPU. Shared assets (wallpapers, SDDM theme) live in `assets/`.
- **Wi-Fi in the installer**: if offline, it finds the Wi-Fi adapter, lists networks, asks for the name and
  password, and saves the connection on the installed system so it joins on first boot.
- **Live ISO**: `iso/docker-build.sh` builds `sushi-linux-<date>-x86_64.iso` in an Arch container (in RAM, any
  host with Docker). It boots to a Sushi menu, shows the maki roll, and offers to start the installer.
- **Effects tiers**: blur, shadows and animations are on only when the hardware can afford
  them (`full`), and off on old or virtual GPUs (`light`). `sushi effects full|light|auto`
  overrides it.
- **Tests / CI**: `make check` (shell syntax, package-list sync, hardware tests), GitHub Actions.

### Fixed (found while testing on a Proxmox VM)
- `install.sh` was committed without its executable bit.
- `bin/sushi` was never committed: a bare `sushi` entry in `.gitignore` matched it.
- Disk prompt only accepted a menu number; it now takes a number or a path.
- Units were started inside the installer chroot, printing "systemd is not running" noise.
- `sushi self-update` ran `git pull` as the user in a root-owned checkout.
- `/etc/issue` printed the OS name twice; GRUB showed "Sushi Linux Linux".
- The 🍣 prompt and banners rendered as boxes on the Linux text console; they are plain
  ASCII there now.
- SDDM pre-selected "Xfce on Wayland", which has no compositor and crashed the greeter.
  Each role now pre-selects the right session, and `lite` hides the broken one.
- No cursor theme was installed (the bare "X" cursor); `adwaita-cursors` is now a dependency.
- Stow conflict between the base and desktop dotfiles: stow folded `~/.config` into a single
  symlink. `~/.config` is now always a real directory and stow runs with `--no-folding`.
- **Hyprland crashed on startup.** Arch ships Hyprland 0.57, which reads only
  `hyprland.lua`. The old `hyprland.conf` was ignored, Hyprland failed to write a default
  config, and it segfaulted. The config is now Lua.
- Waybar showed Hyprland's stock music widget as "Disconnected"; it ships its own config.
- GRUB listed a pile of "(EFI BootNext)" entries; that generator is now disabled, and a
  pacman hook keeps it off after GRUB upgrades.

### Added since
- On VMs with a serial port, the base role enables a serial login (`serial-getty@ttyS0`),
  so Proxmox's xterm.js console works, with copy and paste.

### Tested
| | Result |
|---|---|
| UEFI install, base role (Proxmox VM) | works |
| Legacy BIOS install, base role (Proxmox VM) | works |
| Server role: Docker, sshd, firewall, Tailscale | works |
| `hyprland` role: Hyprland + Waybar on a VirGL display | works, including after a reboot through the SDDM login |
| `desktop` role (KDE Plasma) on a VirGL display | works: Sushi SDDM theme, themed taskbar, wallpaper picker, Firefox, VS Code, Discover, power menu |
| `lite` (XFCE) role | not yet tested |
| Live ISO build | builds (1.3 GB; BIOS + UEFI boot entries, installer bundled); not yet booted |
| Packaged install path | not yet tested (needs an Arch host) |
| Real hardware | not yet tested |

### Known gaps
- The live ISO still says "Arch Linux" in places (boot splash "Welcome to Arch Linux", and a couple of other spots). Needs a rebrand pass in `iso/build.sh`.
- No dual-boot; the installer wipes the whole disk.
- Packages are unsigned (`SigLevel = Optional TrustAll`), and the repo has no LICENSE yet.
- The GPU "old vs modern" check is a PCI-ID heuristic; `sushi doctor` is the backstop.
- Hyprland needs a GPU render node: it cannot start on a plain virtual VGA display.
