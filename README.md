# 🍣 Sushi Linux

> A Linux distro for people who take their rice more seriously than their filesystems.

Sushi Linux is an Arch-based distro that installs itself, themes itself and can
undo its own updates. Part of the Food Linux family, alongside
[Linux Mango](#) and [Aanti Linux](#).

![Sushi Linux spinning boot animation](./sushi.gif)

*The boot animation is a tumbling maki roll rendered live: real 3D math
(rotate, project, z-buffer), not a recorded capture. See [`sushi.c`](./sushi.c).*

> **Status: alpha.** It installs and boots on a BIOS virtual machine and has run on
> one real UEFI desktop. See [What is tested](#what-is-tested) before trusting it with a disk.

## What you get

- **A guided installer** that detects your hardware (CPU, GPU, RAM, firmware, Wi-Fi) and
  recommends a role. It can join Wi-Fi for you and carry the connection over to the installed system.
- **KDE Plasma desktop, themed**: the default *Sushi Neon* look (rainy sushi bar at night,
  pink and cyan, left panel, matching login screen and boot splash), plus the older green
  *classic* look. Firefox, VS Code, the Discover app store and Flathub are set up out of the box.
- **Snapshots and rollback** on Btrfs: a snapshot before and after every update, snapshots in
  the boot menu, one command to go back. Your `/home` is never touched by a rollback.
- **Hardware-aware defaults**: heavy effects are turned down on weak graphics, and machines
  with under 3 GB of RAM or no GPU are steered to the lightweight role.
- **A boot animation nobody asked for.**

And the original selling points, which are all still true:

- 🍣 Boots into a spinning ASCII maki roll instead of a logo
- 🍚 Rice-based init system (systemd, just relabeled)
- 🥢 Package manager accepts chopstick gestures (not really, but it should)
- 🧂 Comes pre-salted

## Install

1. Download the ISO from [Releases](../../releases).
2. Write it to a USB stick with Rufus (**DD image mode**) or balenaEtcher.
3. Boot it. If your PC has Secure Boot on, turn it off first; the ISO is not signed.
4. Press Enter at the Sushi screen to start the installer. It asks for a disk, hostname,
   user, filesystem and role, and **erases the disk you choose** only after you type its path.

The installer needs a network connection (Ethernet, or it will ask for Wi-Fi).

Settings can be given up front instead of prompted:

| Variable | Meaning |
|---|---|
| `SUSHI_USER` | username |
| `SUSHI_ROLE` | `base`, `desktop`, `hyprland`, `lite` or `server` |
| `SUSHI_FS` | `btrfs` (default, snapshots) or `ext4` |
| `SUSHI_WIFI_SSID` / `SUSHI_WIFI_PASS` | join Wi-Fi without prompting |
| `SUSHI_SPLASH=0` | skip the Plymouth boot splash |

## Roles

| Role | What it is |
|---|---|
| `base` | Minimal system with the `sushi` command and GRUB theme |
| `desktop` | KDE Plasma (Wayland), the default |
| `lite` | XFCE, for machines with little RAM or no GPU |
| `hyprland` | Tiling Hyprland setup with Waybar, kitty, wofi and mako |
| `server` | Headless: Docker, Tailscale, SSH, and a default-deny firewall (SSH and Tailscale allowed) |

Switch later with `sushi apply <role>`.

## The `sushi` command

```
sushi info              show machine info
sushi doctor            check this machine against its hardware and suggest fixes
sushi snapshots         list system snapshots (Btrfs installs)
sushi snapshot [note]   take a snapshot now
sushi rollback <n>      boot back into snapshot <n> (your /home is untouched)
sushi theme [name]      show or switch the look: neon | classic (--layout resets panels)
sushi effects [level]   show or set desktop effects: full | light | auto
sushi apply <role>      provision a role
sushi update            update all packages
sushi self-update       pull the latest Sushi Linux scripts and re-run base
sushi splash [N]        play the boot animation
```

### How rollback works

On Btrfs the installer lays the disk out as three subvolumes: `@` (the system), `@home`
and `@snapshots`. `/boot` lives inside `@`, so kernels roll back with the system. snapper and
snap-pac snapshot before and after each `pacman` transaction, and grub-btrfs lists them in GRUB.
`sushi rollback <n>` renames `@` aside (kept as `@.before-rollback-<time>`) and makes a copy of
snapshot `<n>` the new `@`. Reboot to use it. Delete the old subvolume when you are happy.

## What is tested

| Area | State |
|---|---|
| Install on a BIOS VM, desktop role, Btrfs | works: boots to splash, login and desktop |
| Install on a real UEFI desktop (ext4, earlier ISO) | worked |
| Neon login screen, boot splash | seen working on the VM |
| `sushi rollback`, booting a snapshot from GRUB | **not yet tested** |
| UEFI install with the Btrfs layout (ESP on `/efi`) | **not yet tested** |
| `lite` role, packaged install path | **not yet tested** |

Snapshots exist only on new Btrfs installs. See [CHANGELOG.md](./CHANGELOG.md) for known gaps.

## Building it yourself

```bash
make check                 # shellcheck, syntax, package lists, hardware tests
make                       # the boot animation binary and boot.sh
iso/docker-build.sh        # the live ISO, built in an Arch container (needs Docker, ~8 GB RAM)
sudo iso/build.sh          # or directly, on an Arch host with archiso
```

Watch just the boot animation, without installing anything:

```bash
curl -fsSL https://raw.githubusercontent.com/Ishan1522/sushi-linux/main/boot.sh | sh
```

`boot.sh` is generated from `boot.sh.in` plus `sushi.c`, so the two cannot drift apart.

## Repo layout

```
install.sh        the installer
bin/sushi         the sushi command
lib/              shared helpers and hardware detection
base/ desktop/ hyprland/ lite/ server/   one folder per role (provision.sh + packages.txt)
assets/           wallpapers, the Neon theme (assets/neon), the classic SDDM theme
iso/              live ISO build (archiso, run in Docker or on Arch)
packages/         PKGBUILDs for the sushi-* packages
tests/            hardware-detection tests
sushi.c           the boot animation
```

## Notes: a Nix flake

Nothing in this repo uses Nix yet. These are notes for a possible flake, written down so the
idea is not lost.

**Decision: do not rewrite Sushi as NixOS.** A rewrite would discard the installer, the ISO build
and the package scripts, and Btrfs snapshots already deliver the main thing people want from
NixOS: updates that cannot brick the machine. Use Nix as a *build and dev tool* around Sushi,
and keep Arch underneath.

Ideas, smallest first:

1. **`devShells.default`**: `nix develop` gives contributors shellcheck, gcc, make, python3 (for
   `tools/make-wallpaper.py`) and git, so nobody installs them by hand. Lowest risk, most useful.
2. **`packages.default` and `apps.default`**: build `sushi.c` with `stdenv.mkDerivation`, so
   `nix run github:Ishan1522/sushi-linux` plays the boot animation on any machine with Nix.
3. **`checks`**: run what `make check` runs, so `nix flake check` works locally. CI already does
   this in `.github/workflows/check.yml`; this would just make it reproducible.
4. **ISO build** (`packages.iso`): replace `iso/docker-build.sh` with `nix build .#iso`.
   *Open question:* `mkarchiso` needs pacman and an Arch package set, which may not be practical
   inside the Nix sandbox. Check whether `archiso` is usable from nixpkgs before committing to
   this; the Docker build works fine as it is.
5. **A declarative file** (`sushi.toml`: role, theme, extra packages) that `sushi apply` brings
   the machine to match. Gets most of the "declarative" idea with no Nix in the OS itself.

Related, and probably worth more than any of the above for the "its own OS" goal: a **hosted,
signed pacman repository** for the `sushi-*` packages, so Sushi updates arrive through
`pacman -Syu` instead of `sushi self-update` pulling a git checkout.

## License

[MIT](./LICENSE).

---

Built out of spite for boring `neofetch` output. Not affiliated with any actual sushi
(but if any sushi restaurants in the area want to sponsor this distro, submit an issue).
