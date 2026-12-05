# Credits and third-party components

gentoo-switch-deck is a recipe that builds on the work of these projects. Nothing below is redistributed in binary form
by this repository; ebuilds download upstream files at build time.

| Project | Used for | License |
|---|---|---|
| [switchroot](https://wiki.switchroot.org) | L4T kernel 4.9, bootstack, initramfs, BSP packages (`switch-bsp`, `switch-alsa-ucm2`, `switch-joystick-mouse`, …) | GPL-2.0 (kernel) and per package |
| [theofficialgman/l4t-debs](https://github.com/theofficialgman/l4t-debs) | Debian packages of the switchroot/NVIDIA userspace fetched by `overlay/` | per package; NVIDIA components are proprietary (NVIDIA L4T license) and are only downloaded, never redistributed |
| [theofficialgman/FFmpeg](https://github.com/theofficialgman/FFmpeg) | `portage/patches/…/nvv4l2.patch` (NVIDIA nvv4l2 decoder for FFmpeg 6.1) | the new files carry MIT (CTCaer) and BSD-style (NVIDIA) headers; built into FFmpeg (LGPL-2.1-or-later) |
| [bell07/gentoo-switch_overlay](https://gitlab.com/bell07/gentoo-switch_overlay) | Gentoo overlay: xorg-server 1.20, joycond, switch-l4t-configs, systemd-utils 255, onboard | GPL-2.0 |
| [SildurFX/Switchdeck](https://github.com/SildurFX/Switchdeck) | Steam ARM64 for the Switch; `steam/patch-launch-steam.py` modifies its `launch-steam.sh`; Proton 11 Armv8.0 FEX build | GPL-3.0 |
| [hekate](https://github.com/CTCaer/hekate) (CTCaer) | bootloader, Joy-Con BT dump | GPL-2.0 |
| [box64](https://github.com/ptitSeb/box64) | x86_64 emulation (overlay ebuild) | MIT |
| [MangoHud](https://github.com/flightlessmango/MangoHud), [Onboard](https://launchpad.net/onboard), [Moonlight](https://moonlight-stream.org), [Prism Launcher](https://prismlauncher.org) | installed packages | MIT / GPL-3.0 / GPL-3.0 / GPL-3.0 |
| [Gentoo](https://www.gentoo.org) | distribution; `boot/*.svg` and `boot/*.bmp` (boot logo, hekate icon) are derivatives of the Gentoo logo | CC-BY-SA 2.5 (not GPL), © Gentoo Foundation |

Everything else in this repository (scripts, configuration, documentation) is GPL-3.0-or-later.

Gentoo and the Gentoo logo are trademarks of the Gentoo Foundation, Inc.

Nintendo Switch and Joy-Con are trademarks of Nintendo. NVIDIA, Tegra and Jetson are trademarks of NVIDIA. Steam and
Proton are trademarks of Valve. This project is not affiliated with or endorsed by any of them.
