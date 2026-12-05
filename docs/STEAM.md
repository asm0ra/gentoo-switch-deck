# Steam on the Switch

Steam runs as the **native ARM64 client** set up by [Switchdeck](https://github.com/SildurFX/Switchdeck) (SildurFX).
Windows games run through **Proton 11.0-2e Armv8.0 (FEX)** — an ARM build of Proton with FEX for the old 4.9 kernel.
x86 Proton through box64 also works but is far slower and crashed in our tests (Unity games).

The image already contains what the client needs from the system: box64 (TEGRAX1 build, overlay), gtk+:2, OpenAL,
libvdpau, mit-krb5, ibus, lsof (Steam refuses to work reliably without it), kdialog, xinput, uinput access.

## Install

Tested path: an existing switchroot Ubuntu with Switchdeck, migrated by `install-to-sd.sh` (the home directory with
`~/.local/share/Steam` is kept). On a fresh install use Switchdeck's `install-steam.sh`: it targets Ubuntu/Fedora, its
distribution-specific steps (apt/dnf, systemd zram, sudoers) are not needed on Gentoo — the image provides the
equivalents. *A clean install on Gentoo has not been tested yet.*

Then apply the Gentoo/OpenRC changes to Switchdeck's launcher and block Steam self-updates
(Steam builds newer than 2026-04-15 crash on the Switch with "illegal instruction"):

```sh
python3 steam/patch-launch-steam.py ~/.local/share/Steam/launch-steam.sh
cp steam/steam.cfg ~/.local/share/Steam/steam.cfg
```

`patch-launch-steam.py` (safe to run again):

- disables Switchdeck's self-update (it would overwrite these changes),
- `PROTON_USE_XALIA=0` (xalia used ~60% CPU and ~300 MB),
- `PROTON_NO_FSYNC=1` (no fsync backport in the switchroot 4.9 kernel),
- box64 translation cache (`BOX64_DYNACACHE`),
- game mode for **every** Steam game (detected by Steam's `reaper` process) — default mode 2 unloads the Steam web
  helper and the Plasma panel; per game: `SD_GAMEMODE=1 %command%` (web helper only) or `SD_GAMEMODE=0 %command%` (off),
- Plasma stop/restart without systemd (`kquitapp6` / `plasmashell`), `kded6` is kept (volume keys live there),
- MangoHud for all games: `MANGOHUD=1` (Vulkan/Proton) + `libMangoHud_shim.so` preload (OpenGL games); the Steam client
  itself is skipped by MangoHud's built-in blacklist.

## Proton 11 ARM (FEX)

```sh
cd ~/.local/share/Steam/compatibilitytools.d     # mkdir -p first
wget https://github.com/SildurFX/Switchdeck-Extras/releases/download/Proton-11.0-2e-Armv8.0/Proton.11.0-2e.Armv8.0.FEX.tar.gz
tar xzf Proton.11.0-2e.Armv8.0.FEX.tar.gz && rm Proton.11.0-2e.Armv8.0.FEX.tar.gz
```

Restart Steam, then Settings → Compatibility → default tool *Proton 11.0-2e Armv8.0 (FEX)*. FEX does not support
32-bit games — use Proton Experimental for those. Recommended Steam settings (Switchdeck): Library → Low Bandwidth,
Low Performance, Disable Community Content; Controller → Combine Joy-Con pairs.

## Gamepad not detected in a game

The ARM Steam client does not create its virtual gamepad, but with Steam Input enabled it still tells the game to
ignore the Joy-Con (`SDL_GAMECONTROLLER_IGNORE_DEVICES`) — the game ends up with no controller. Fix per game, with
Steam closed:

```sh
python3 steam/steam-app-gamepad-fix.py <appid> 'SDL_GAMECONTROLLER_IGNORE_DEVICES= %command%'
```

(sets Steam Input off for the game and the launch options; Portal 2 = 620). Source games may also need
"Allow gamepad" in their own settings.

## What runs

- Linux-native and light games: good (Portal 2 has a native ARM64 build).
- Light Windows games via Proton 11 FEX: playable (Awaria tested).
- Heavy 3D Windows games: not playable on 4 GB / Cortex-A57 — stream them from a PC with Moonlight.
- Games with anti-cheat that blocks Linux (Rainbow Six Siege, Apex, PUBG…): no.

## Moonlight

Use 1280×720 (the panel resolution): the patched nvv4l2 decoder corrupted the heap and crashed at 1920×1080.
If the PC runs Sunshine, set `gamepad = x360` in `sunshine.conf` — with `auto` it emulates a Nintendo Switch Pro
controller for a Joy-Con client and the buttons are mixed up in PC games.
