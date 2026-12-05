# Troubleshooting and findings

Problems hit while bringing Gentoo up on the Switch, with causes and the fixes now built into the recipe.

| Symptom | Cause | Fix (where) |
|---|---|---|
| Boot stops at the splash, no network | the switchroot initramfs runs `init 2`; in Gentoo runlevel 2 is `nonetwork` | inittab `l2` → `openrc default` (`rootfs-config.sh`) |
| No Wi-Fi, no module autoload, SDDM hangs after "Logind interface found" | udev/systemd-utils ≥ 257 does not work on kernel 4.9 ("Protocol driver not attached") | mask `>=sys-apps/systemd-utils-257`, use `systemd-utils-255.18::switch` (`portage/package.mask`) |
| SDDM waits forever for a seat | no `master-of-seat` device on Tegra fb | udev rule `69-nvidia-seat.rules` (`switchroot-bsp`) |
| X: "Failed to initialize the NVIDIA graphics device", nvpmodel hangs | nvgpu loads firmware from `/lib/firmware/gm20b/` | symlinks gm20b → tegra21x (`nvidia-l4t-bin`) |
| Black screen with the KDE gear, mouse works | NVIDIA's `tegra/libdrm.so.2` (nvdc) and `libnvgbm` have the SONAMEs of the system libdrm/libgbm and shadow them via ld.so.conf → kwin_x11 "undefined symbol drmSyncobjEventfd / gbm_bo_get_fd_for_plane" | rename + `patchelf --set-soname` (`nvidia-l4t-bin`). Plain `mv` is not enough: ldconfig recreates the symlink from the SONAME |
| Volume keys and all global shortcuts dead | without systemd kglobalacceld starts late and has no D-Bus activation; shortcuts get "none" | `org.kde.kglobalaccel.service` D-Bus file (`rootfs-config.sh`) |
| No sound (PipeWire shows only "stereo-fallback") | alsa-lib 1.2.16 does not find the old-layout UCM profile | switchroot UCM in `Tegra/…` + `conf.d/tegra-snd-t210r` link (`switchroot-bsp`) |
| On-screen keyboard does not pop up | Onboard needs AT-SPI: `dev-python/pyatspi` and `dev-qt/qtbase[accessibility]` (+ qtdeclarative, kwin, kwin-x11) | `portage/package.use/plasma`, `sets/switch` |
| No 5 GHz networks | BCM4356 nvram has `ccode=0`; no country = no 5 GHz | `wifi-regdom` service, `WIFI_REGDOM` in config |
| Slow Wi-Fi | brcmfmac power save | NetworkManager `wifi.powersave=2` |
| Steam closes right after start | `steamui.so` needs `libgtk-x11-2.0.so.0`; web helper needs `libibus-1.0.so.5`; "lsof is required" | gtk+:2, ibus, lsof, openal, libvdpau, mit-krb5 in `sets/switch` |
| Games: "pv-locale-gen" / "Missing game files" after migration | `steamapps/common` (games **and** Proton/runtimes) was not copied, Steam still has the manifests | with Steam closed move the `appmanifest_*.acf` of empty folders away; Steam re-downloads the tools |
| Joy-Con not found over Bluetooth | switchroot pairs them with the keys from the Switch OS, Linux discovery does not see them | hekate → Tools → Dump Joy-Con BT; the initramfs imports `switchroot/joycon_mac.ini` |
| Games ignore the Joy-Con | see [STEAM.md](STEAM.md) (Steam Input on ARM) | `steam-app-gamepad-fix.py` |
| Moonlight crashes after ~8 s ("corrupted size vs. prev_size") | patched nvv4l2 decoder at 1920×1080 | stream at 1280×720 |
| Buttons mixed up in PC games via Moonlight | Sunshine `gamepad=auto` emulates a Switch Pro controller | Sunshine `gamepad = x360`; SDL mapping `sdl-joycon.sh` on the Switch |
| Mouse mode "randomly" off | switchroot's Capture button = `disable-all` in the X joystick driver | override in `60-switch-joycon-minus.conf`; use `−` |
| `usb-net` fails, dnsmasq "junk found in command line" | interface name `(unnamed net_device)` before the gadget binds; `[ -s UDC ]` is always true on sysfs | fixed in `usb-net.initd` |
| `/usr/sbin` became a directory / `/usr` mode 700 after unpacking binpkgs | tar without `--keep-directory-symlink`; several binpkgs in one tar stream | `scripts/safe-extract.sh`, one package at a time |

## Useful commands on the Switch

```sh
rc-status                         # services
cat /var/log/rc.log               # OpenRC boot log
tegrastats                        # CPU/GPU load, clocks, temperatures
nvpmodel -q                       # power profile (0 Console, 1 Handheld)
iw reg get                        # Wi-Fi country
bluetoothctl devices Paired       # paired Joy-Con
```

From the PC with the SD card in USB mass storage mode: `scripts/sd-diag.sh /dev/sdX [text|gui]` copies the logs of the
last boot and can switch to a text-only boot (no SDDM, verbose OpenRC).
