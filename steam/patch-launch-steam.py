#!/usr/bin/env python3
# Applies Gentoo/OpenRC patches to launch-steam.sh from Switchdeck (version with SD_GAMEMODE).
# Usage: python3 -I patch-launch-steam.py launch-steam.sh   (safe to run repeatedly)
import sys

p = sys.argv[1]
s = open(p).read()
K = "killall"


def rep(old, new, must=True):
    global s
    if new in s:
        return
    n = s.count(old)
    if n != 1:
        if must:
            sys.exit("not found/ambiguous: " + old[:80])
        return
    s = s.replace(old, new)


# 1) do not let Switchdeck self-update on launch (the update would overwrite these patches; update manually)
rep('UPDATE_CHECK="true"', 'UPDATE_CHECK="false"                    # Gentoo: update manually, otherwise it overwrites the patches (patch-launch-steam.py)')

# 2) xalia is not needed in Proton: 60% CPU and ~300 MB
rep('export PROTON_USE_WOW64=1               # Use wow64 mode',
    'export PROTON_USE_WOW64=1               # Use wow64 mode\n'
    'export PROTON_USE_XALIA=0                # Gentoo: xalia (Wine accessibility for gamepads) eats 60% CPU and ~300 MB')

# 3) fsync: no backport in our switchroot 4.9 kernel (it exists only in newer kernels)
rep('export PROTON_NO_FSYNC=0 ', 'export PROTON_NO_FSYNC=1 ')

# 4) box64 translation cache between runs
line = [l for l in s.splitlines() if l.startswith('export BOX64_DYNAREC_BIGBLOCK=')][0]
rep(line + '\n', line + '\n'
    'export BOX64_DYNACACHE=1                # Gentoo: save translated code to disk, so repeated launches are faster\n'
    'export BOX64_DYNACACHE_FOLDER="$HOME/.cache/box64-dynacache"\n')

# 5) game mode for ANY Steam game (reaper process), mode 2 by default
rep('''                [ -r "$p/environ" ] && grep -zq "^SD_GAMEMODE=" "$p/environ" 2>/dev/null && echo "${p##*/}" && return 0
            done
            return 1''',
    '''                [ -r "$p/environ" ] && grep -zq "^SD_GAMEMODE=" "$p/environ" 2>/dev/null && echo "${p##*/}" && return 0
            done
            # Gentoo/Switch: mode for ANY game; Steam launches each one via "reaper SteamLaunch AppId=...";
            # disable for a game: SD_GAMEMODE=0 %command%, soft mode (panel not stopped): SD_GAMEMODE=1 %command%
            for p in /proc/[0-9]*; do
                [ -r "$p/comm" ] && read -r c < "$p/comm" 2>/dev/null && [ "$c" = "reaper" ] || continue
                tr '\\0' ' ' < "$p/cmdline" 2>/dev/null | grep -q "SteamLaunch AppId=" || continue
                grep -zq "^SD_GAMEMODE=0" "$p/environ" 2>/dev/null && continue
                echo "${p##*/}" && return 0
            done
            return 1''')
rep('grep -zq "^SD_GAMEMODE=2" "/proc/$GAME_PID/environ" 2>/dev/null && FLAG=2 || FLAG=1',
    'if grep -zq "^SD_GAMEMODE=1" "/proc/$GAME_PID/environ" 2>/dev/null; then FLAG=1; else FLAG=2; fi   # Gentoo: default 2')

# 6) stop/restore Plasma without systemd; leave kded6 alone (it handles the volume buttons)
old_stop = [l for l in s.splitlines() if 'systemctl --user stop plasma-plasmashell.service' in l]
if old_stop:
    i = s.index(old_stop[0])
    j = s.index('\n', s.index('\n', i) + 1)          # the stop line + the next line that kills services
    block = s[i:j]
    if 'kded6' in block:
        s = s[:i] + ('                    # Gentoo/OpenRC: no systemd; keep kded6 (it handles the volume buttons)\n'
                     '                    kquitapp6 plasmashell >/dev/null 2>&1 || %s plasmashell 2>/dev/null\n'
                     '                    %s -9 krunner kdeconnectd DiscoverNotifier drkonqi 2>/dev/null' % (K, K)) + s[j:]
    else:
        sys.exit("Plasma stop block changed; check manually")

start_lines = [l for l in s.splitlines() if 'systemctl --user start plasma-plasmashell.service' in l]
if start_lines:
    a = s.index('systemctl --user reset-failed plasma-plasmashell.service')
    a = s.rfind('\n', 0, a) + 1
    b = s.index(start_lines[0]); b = s.index('\n', b)
    # leave the tail after start (kstart krunner, unset V) as is; without kstart6 it simply does nothing
    s = s[:a] + ('                    # Gentoo/OpenRC: restore the panel (without the Steam runtime libraries in the environment)\n'
                 '                    pgrep -x plasmashell >/dev/null || env -u LD_LIBRARY_PATH -u LD_PRELOAD setsid -f plasmashell >/dev/null 2>&1 </dev/null') + s[b:]

# 7) MangoHud (full overlay + 60 FPS limit from /etc/MangoHud.conf) for all Steam games
rep('export BOX64_DYNACACHE_FOLDER="$HOME/.cache/box64-dynacache"\n',
    'export BOX64_DYNACACHE_FOLDER="$HOME/.cache/box64-dynacache"\n'
    'export MANGOHUD=1                       # Gentoo/Switch: performance overlay and 60 FPS limit (/etc/MangoHud.conf)\n')

# 8) MangoHud always: preload for OpenGL games (Portal 2 and other native ones) across the whole Steam process tree;
#    the client itself (steam, steamwebhelper) is skipped by MangoHud via its built-in blacklist. Config: /etc/MangoHud.conf.
rep('export MANGOHUD=1                       # Gentoo/Switch: performance overlay and 60 FPS limit (/etc/MangoHud.conf)\n',
    'export MANGOHUD=1                       # Gentoo/Switch: performance overlay and 60 FPS limit (/etc/MangoHud.conf)\n'
    'export MANGOHUD_CONFIGFILE=/etc/MangoHud.conf\n'
    'export LD_PRELOAD="/usr/lib64/libMangoHud_shim.so${LD_PRELOAD:+:$LD_PRELOAD}"   # Gentoo: MangoHud in OpenGL games\n')

open(p, 'w').write(s)
print("ok")
