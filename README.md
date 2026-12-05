# gentoo-switch-deck

**Gentoo Linux for the Nintendo Switch 1, set up like a Steam Deck** — KDE Plasma (X11) with a self-docking on-screen
keyboard, Joy-Con as gamepad *and* mouse, native ARM64 Steam with Proton 11 (FEX), MangoHud everywhere, Moonlight
streaming from your PC, power profiles and a firewall. Built on the [switchroot](https://wiki.switchroot.org) L4T stack
and the [bell07 Gentoo overlay](https://gitlab.com/bell07/gentoo-switch_overlay).

This repository is a **recipe**, not a prebuilt image: you build the root filesystem yourself in an arm64 chroot on
an x86_64 Linux PC (qemu-user + Gentoo binhost), then install it onto the SD card over USB. NVIDIA L4T drivers and
switchroot boot files are downloaded from their upstream locations during the build and are not redistributed here.
**An image you build contains NVIDIA proprietary files — use it yourself, do not redistribute it.**

## Status

Works and is used daily on **one** device: Nintendo Switch (2019, Mariko), switchroot kernel 4.9.140-l4t,
NVIDIA L4T 32.7.4, Plasma 6.7 X11. Erista (2017), Lite and OLED models are **untested** — reports welcome.
The scripts in this repository are a cleaned, parametrized version of that setup and have not yet been re-run end to
end on a fresh machine — expect rough edges and please open issues. Provided as is, without warranty (GPL-3.0).

## Features

| Area | What you get |
|---|---|
| Desktop | KDE Plasma 6.7 on X11 (the last Plasma with an X11 session; L4T 32.7 has no GBM, Wayland is not possible), 1.25 scale, no screen locker, no blur, Baloo off |
| On-screen keyboard | Onboard pops up on text input and docks at the bottom, maximized windows shrink above it (needs `qtbase[accessibility]`, enabled here) |
| Joy-Con | rails (serial) and Bluetooth (hekate "Dump Joy-Con BT"), joycond pairs; `+` keyboard, `−` gamepad/mouse mode, `−`+`+` (hold) force-quit a game, mouse mode switches off by itself while a game runs |
| Steam | native ARM64 Steam client via [Switchdeck](https://github.com/SildurFX/Switchdeck), Windows games via Proton 11 ARM (FEX), game mode unloads the Steam web helper and the Plasma panel (~750 MB) while you play |
| MangoHud | full overlay in every Steam game (Vulkan and OpenGL; Minecraft: enable MangoHud in Prism Launcher's settings), 60 FPS cap, Tegra GPU load/clock and temperatures |
| Moonlight | hardware decoding (nvv4l2 ffmpeg), positional Xbox-like Joy-Con mapping |
| Power | Console clocks in games and on AC, Handheld clocks on battery (nvpmodel), no suspend on AC |
| Boot | text boot (services visible) instead of the switchroot splash, console rotated to landscape |
| System | OpenRC, zram + SD-friendly writeback, weekly TRIM, Wi-Fi 5 GHz fix (country code), iptables firewall, USB networking + serial console over the cable |
| Extras | Prism Launcher + Java 17, CPU/GPU temperature in the panel, fastfetch, htop |

## Why kernel 4.9?

It is NVIDIA's L4T kernel for the Tegra X1, maintained by switchroot. Only it has the working GPU driver with Vulkan,
hardware video, sleep, Joy-Con rails and dock support; on current mainline kernels the Switch boots but without usable
graphics or suspend. Every gaming-capable Linux on the Switch uses it. Upstream 4.9 stopped receiving fixes in 2023,
so the image drops incoming traffic by default except ICMP, DHCP, SSH over the USB cable and a few LAN
discovery ports (mDNS, Steam LAN); see `FW_*` in `config.example.sh` — do not expose the device to untrusted networks or run it as a server.

## Quick start

1. **Build host**: any x86_64 Linux with qemu-user static (binfmt for aarch64), ~60 GB free, a Gentoo arm64 stage3
   (OpenRC) unpacked to `BUILD_ROOT`. Details: [docs/BUILD.md](docs/BUILD.md).
2. `cp config.example.sh config.sh` and edit it (user name, timezone, Wi-Fi country, SSH key, firewall networks).
3. Build: `sudo scripts/build-image.sh` → `switch-gentoo-root.tar.zst` in `BUILD_OUT`; copy it to `IMAGE`.
4. Switch with hekate and the switchroot SD layout (`SWITCH SD` FAT + Linux root partition, usually an existing
   switchroot Ubuntu install): hekate → Tools → USB Tools → SD Card, connect USB.
5. Install: `sudo scripts/install-to-sd.sh /dev/sdX`. It migrates SSH host keys and Wi-Fi profiles,
   plus the password and home of the old user — set `MIGRATE_USER=<old name>` if it differs from `SWITCH_USER`, or
   `MIGRATE_USER=none`. Without a migrated password it asks for one (or set `SWITCH_PASSWORD_HASH`).
   Later updates: `sudo scripts/sd-update.sh /dev/sdX` (keeps home, accounts, keys and network state; system users
   added by new packages are not merged into the existing passwd/group — reinstall if a new service needs one).
6. In hekate: Tools → **Dump Joy-Con BT** (Joy-Con attached) once, then Launch → *L4T Gentoo*.
7. Steam: see [docs/STEAM.md](docs/STEAM.md).

## Controls

| Joy-Con | Action |
|---|---|
| `+` | show/hide the on-screen keyboard |
| `−` (short) | gamepad ↔ mouse mode (on-screen hint) |
| `−` + `+` (hold 1.5 s) | force-quit the running game |
| stick / ZR / ZL | mouse cursor / left click / right click (mouse mode) |
| L + R | pair two detached Joy-Con into one gamepad (joycond) |
| Volume +/− | system volume |

## Documentation

- [docs/BUILD.md](docs/BUILD.md) — build host, chroot, binhost, distcc, image build
- [docs/STEAM.md](docs/STEAM.md) — Steam ARM, Proton 11 FEX, game mode, per-game gamepad fix
- [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) — known problems and the fixes found while building this

## Credits

switchroot (kernel, L4T packaging, initramfs), theofficialgman (l4t-debs, nvv4l2 FFmpeg), bell07 (Gentoo overlay),
SildurFX (Switchdeck), CTCaer (hekate), the Gentoo project. Details and licenses: [NOTICE.md](NOTICE.md).

## License

GPL-3.0-or-later ([LICENSE](LICENSE)). Third-party components keep their own licenses, see [NOTICE.md](NOTICE.md).
Nintendo Switch is a trademark of Nintendo; this project is not affiliated with Nintendo, NVIDIA, Valve or Gentoo.
