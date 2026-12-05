#!/bin/bash
# Configure the Gentoo root for the Switch INSIDE the arm64 chroot (idempotent).
# build-image.sh copies rootfs/files/ and config.sh to /root/switch-files/ and runs this script.
set -euo pipefail
F=/root/switch-files
# shellcheck source=/dev/null
. $F/config.sh
U=$SWITCH_USER

# --- time, locale, hostname
ln -sf /usr/share/zoneinfo/$SWITCH_TIMEZONE /etc/localtime; echo "$SWITCH_TIMEZONE" > /etc/timezone
echo "$SWITCH_LOCALES" | tr ';' '\n' > /etc/locale.gen
locale-gen >/dev/null
eselect locale set "$SWITCH_LANG" >/dev/null
echo "hostname=\"$SWITCH_HOSTNAME\"" > /etc/conf.d/hostname
printf '127.0.0.1\t%s localhost\n::1\t\t%s localhost\n' "$SWITCH_HOSTNAME" "$SWITCH_HOSTNAME" > /etc/hosts

# --- the switchroot initramfs runs "init 2"; in Gentoo runlevel 2 is "nonetwork" -> make it the normal default
sed -i 's|^l2:2:wait:/sbin/openrc nonetwork|l2:2:wait:/sbin/openrc default|; s|^f0:12345:respawn:/sbin/agetty 9600 ttyAMA0|#&|' /etc/inittab
grep -q '^l2:2:wait:/sbin/openrc default' /etc/inittab
# getty only on tty1: SDDM starts X on VT2, an agetty on tty2 steals the terminal and X hangs after the driver loads
sed -i 's|^\(c[2-6]:2345:respawn:/sbin/agetty\)|#\1|' /etc/inittab
# serial console over the USB cable (ttyGS0, created by the usb-net service); /dev/ttyACM0 on the PC
grep -q ttyGS0 /etc/inittab || echo 'g0:2345:respawn:/sbin/agetty -L 115200 ttyGS0 vt100' >> /etc/inittab
# OpenRC boot log in /var/log/rc.log
sed -i 's|^#rc_logger="NO"|rc_logger="YES"|' /etc/rc.conf

# --- keep kernel interface names (wlan0), like switchroot Ubuntu (imported NetworkManager profiles bind to it)
ln -sf /dev/null /etc/udev/rules.d/80-net-setup-link.rules

# --- fstab: root by label (the switchroot initramfs finds it by the id= from the hekate ini)
cat > /etc/fstab <<'FST'
LABEL=SWR-GEN  /     ext4  defaults,noatime  0 1
tmpfs          /tmp  tmpfs defaults,nosuid,nodev,size=1G 0 0
FST

# --- main user (install-to-sd.sh can migrate the password hash from switchroot Ubuntu; otherwise set it on first boot)
getent group plugdev >/dev/null || groupadd -r plugdev
id "$U" >/dev/null 2>&1 || useradd -m -u "$SWITCH_UID" -s /bin/bash "$U"
usermod -aG wheel,audio,video,input,plugdev,usb,users,cdrom "$U" 2>/dev/null || usermod -aG wheel,audio,video,input,plugdev,users "$U"
echo 'permit persist :wheel' > /etc/doas.conf; chmod 0400 /etc/doas.conf
install -d -m700 -o "$U" -g "$U" /home/$U/.ssh
if [ -n "${SSH_AUTHORIZED_KEY:-}" ]; then
	grep -qxF "$SSH_AUTHORIZED_KEY" /home/$U/.ssh/authorized_keys 2>/dev/null || echo "$SSH_AUTHORIZED_KEY" >> /home/$U/.ssh/authorized_keys
	chown "$U:$U" /home/$U/.ssh/authorized_keys; chmod 600 /home/$U/.ssh/authorized_keys
fi

# --- SSH: keys only, no root login
mkdir -p /etc/ssh/sshd_config.d
printf 'PasswordAuthentication no\nKbdInteractiveAuthentication no\nPermitRootLogin no\n' > /etc/ssh/sshd_config.d/10-switch.conf
grep -q '^Include /etc/ssh/sshd_config.d' /etc/ssh/sshd_config || sed -i '1i Include /etc/ssh/sshd_config.d/*.conf' /etc/ssh/sshd_config

# --- display manager
sed -i 's/^DISPLAYMANAGER=.*/DISPLAYMANAGER="sddm"/' /etc/conf.d/display-manager

# --- on-screen keyboard Onboard in Plasma X11 (the packaged autostart is GNOME/Unity/MATE only):
#     tray icon, auto-show on text input (AT-SPI), docked at the bottom, shrinks the work area (Steam Deck style)
cat > /etc/xdg/autostart/onboard-kde.desktop <<'OB'
[Desktop Entry]
Type=Application
Name=Onboard
GenericName=Onscreen keyboard
Exec=onboard --startup-delay=3.0
Icon=onboard
NoDisplay=true
OnlyShowIn=KDE;
X-KDE-autostart-phase=2
OB
mkdir -p /etc/dconf/db/local.d /etc/dconf/profile
printf 'user-db:user\nsystem-db:local\n' > /etc/dconf/profile/user
cat > /etc/dconf/db/local.d/10-onboard <<'OB'
[org/onboard]
show-status-icon=true
start-minimized=true

[org/onboard/auto-show]
enabled=true
keyboard-device-detection-enabled=false
tablet-mode-detection-enabled=false
hide-on-key-press=false

[org/onboard/window]
docking-enabled=true
docking-edge='bottom'
docking-shrink-workarea=true

[org/gnome/desktop/interface]
toolkit-accessibility=true

[org/gnome/desktop/a11y/applications]
screen-keyboard-enabled=true
OB
dconf update 2>/dev/null || true
# Onboard sees text fields only through AT-SPI (needs dev-qt/qtbase[accessibility])
mkdir -p /etc/xdg/plasma-workspace/env
cat > /etc/xdg/plasma-workspace/env/10-onboard-a11y.sh <<'OB'
export QT_ACCESSIBILITY=1
export QT_LINUX_ACCESSIBILITY_ALWAYS_ON=1
export GTK_MODULES=gail:atk-bridge
export GNOME_ACCESSIBILITY=1
OB

# --- without systemd kglobalacceld starts late (XDG autostart) and has no D-Bus activation file: Plasma components
#     register their shortcuts before the daemon exists and end up with "none" (volume keys and all global shortcuts dead)
cat > /usr/share/dbus-1/services/org.kde.kglobalaccel.service <<'KG'
[D-BUS Service]
Name=org.kde.kglobalaccel
Exec=/usr/libexec/kglobalacceld
KG

# --- KDE defaults: scale for the 720p panel, faster animations, no blur/translucency, no Baloo indexing,
#     no screen locker (there is no keyboard on the lock screen), no suspend on AC (screen off after 10 min)
FONT_DPI=$(awk -v s="$DESKTOP_SCALE" 'BEGIN { printf "%d", 96 * s + 0.5 }')
cat > /etc/xdg/kdeglobals <<KD
[KScreen]
ScaleFactor=$DESKTOP_SCALE
ScreenScaleFactors=DSI-0=$DESKTOP_SCALE;DP-0=$DESKTOP_SCALE;HDMI-0=$DESKTOP_SCALE;

[KDE]
AnimationDurationFactor=0.5
KD
printf '[General]\nforceFontDPI=%s\n' "$FONT_DPI" > /etc/xdg/kcmfonts
printf '[Plugins]\nblurEnabled=false\ncontrastEnabled=false\nkwin4_effect_translucencyEnabled=false\n' > /etc/xdg/kwinrc
printf '[Basic Settings]\nIndexing-Enabled=false\n' > /etc/xdg/baloofilerc
cat > /etc/xdg/kscreenlockerrc <<'KS'
[Daemon]
Autolock=false
LockOnResume=false
Timeout=0
KS
cat > /etc/xdg/powerdevilrc <<'PD'
[AC][SuspendAndShutdown]
AutoSuspendAction=0

[AC][Display]
TurnOffDisplayWhenIdle=true
TurnOffDisplayIdleTimeoutSec=600
PD

# --- memory/SD tuning: prefer zram swap, small dirty buffers (large write-backs to the SD card cause stalls)
printf 'vm.swappiness=100\nvm.page-cluster=0\nvm.vfs_cache_pressure=50\nvm.dirty_background_bytes=16777216\nvm.dirty_bytes=67108864\n' > /etc/sysctl.d/99-switch-perf.conf

# --- Wi-Fi: country code (5 GHz) and no power saving (brcmfmac power save cuts throughput a lot)
mkdir -p /etc/NetworkManager/conf.d /etc/conf.d
printf '[connection]\nwifi.powersave=2\n' > /etc/NetworkManager/conf.d/20-wifi-powersave-off.conf
echo "REGDOM=\"$WIFI_REGDOM\"" > /etc/conf.d/wifi-regdom
cat > /etc/init.d/wifi-regdom <<'WR'
#!/sbin/openrc-run
# Wi-Fi regulatory domain: the BCM4356 (ccode=0 in nvram) does not see 5 GHz networks until a country is set
description="Set Wi-Fi regulatory domain"
depend() { need udev; before NetworkManager; }
start() {
	ebegin "Wi-Fi regulatory domain ${REGDOM:-US}"
	i=0; while [ ! -e /sys/class/net/wlan0 ] && [ $i -lt 20 ]; do sleep 0.5; i=$((i+1)); done
	iw reg set "${REGDOM:-US}"
	eend $?
}
WR
chmod 0755 /etc/init.d/wifi-regdom

# --- Joy-Con: «+» on-screen keyboard, «−» gamepad/mouse mode, «−»+«+» (hold) force-quit a game,
#     mouse mode is switched off automatically while a game runs
install -m 0755 $F/joycon-osk /usr/local/bin/joycon-osk
cat > /etc/xdg/autostart/joycon-osk.desktop <<'JC'
[Desktop Entry]
Type=Application
Name=Joy-Con helper (on-screen keyboard, mode toggle)
Exec=/usr/local/bin/joycon-osk
NoDisplay=true
OnlyShowIn=KDE;
X-KDE-autostart-phase=2
JC
# «−» no longer rotates the screen and Capture no longer toggles the mouse (switchroot 50-joystick.conf overrides)
install -m 0644 $F/60-switch-joycon-minus.conf /usr/share/X11/xorg.conf.d/60-switch-joycon-minus.conf
install -m 0755 $F/joycon-bt-pair /usr/local/sbin/joycon-bt-pair
# positional (Xbox-like) Joy-Con mapping for SDL apps (Moonlight etc.)
install -D -m 0644 $F/sdl-joycon.sh /etc/xdg/plasma-workspace/env/20-sdl-joycon.sh
install -m 0755 $F/moonlight-switch /usr/local/bin/moonlight-switch
if [ -f /usr/share/applications/com.moonlight_stream.Moonlight.desktop ]; then
	mkdir -p /usr/local/share/applications
	sed 's|^Exec=.*|Exec=/usr/local/bin/moonlight-switch|; s|^TryExec=.*|TryExec=/usr/local/bin/moonlight-switch|' \
		/usr/share/applications/com.moonlight_stream.Moonlight.desktop > /usr/local/share/applications/com.moonlight_stream.Moonlight.desktop
fi

# --- weekly TRIM of the SD card (a service: the Switch sleeps far more often than it reboots)
install -m 0755 $F/fstrim-weekly /usr/local/sbin/fstrim-weekly
printf '#!/sbin/openrc-run\ndescription="Weekly TRIM of the SD card"\ncommand=/usr/local/sbin/fstrim-weekly\nsupervisor=supervise-daemon\ndepend() { after localmount; }\n' > /etc/init.d/fstrim-weekly
chmod 0755 /etc/init.d/fstrim-weekly

# --- power profile: game running or on AC -> nvpmodel Console, on battery -> Handheld
install -m 0755 $F/switch-power-profile /usr/local/sbin/switch-power-profile
printf '#!/sbin/openrc-run\ndescription="Switch power profile: Console in games/on AC, Handheld on battery"\ncommand=/usr/local/sbin/switch-power-profile\nsupervisor=supervise-daemon\ndepend() { after nvpmodel; }\n' > /etc/init.d/switch-power-profile
chmod 0755 /etc/init.d/switch-power-profile

# --- CPU/GPU temperature in the bottom panel (ksystemstats does not see the Tegra thermal zones) + one-time panel insert
rm -rf /usr/share/plasma/plasmoids/org.switch.temperature
cp -r $F/plasmoid-temperature /usr/share/plasma/plasmoids/org.switch.temperature
install -D -m 0644 $F/plasma-update-switch-temperature.js /usr/share/plasma/shells/org.kde.plasma.desktop/contents/updates/switch-temperature.js

# --- MangoHud: full overlay + 60 FPS cap (60 Hz panel, saves battery); Tegra GPU stats via switch-hud-stat
install -m 0755 $F/switch-hud-stat /usr/local/bin/switch-hud-stat
cat > /etc/MangoHud.conf <<'MH'
# Enabled for Steam games by the patched launch-steam.sh (MANGOHUD=1 + preload) and for Minecraft by Prism Launcher.
fps_limit=60
position=top-left
font_size=18
background_alpha=0.4
fps
frametime
frame_timing
cpu_stats
cpu_mhz
core_load
ram
swap
battery
battery_watt
battery_time
custom_text=Tegra
exec=/usr/local/bin/switch-hud-stat
toggle_hud=Shift_R+F12
MH

# --- firewall (iptables legacy; restored at boot by the OpenRC iptables/ip6tables services)
#     incoming: dropped except loopback, replies, ICMP, SSH (USB cable + FW_SSH_FROM), DHCP, mDNS/Steam LAN
v4=/var/lib/iptables/rules-save; v6=/var/lib/ip6tables/rules-save
mkdir -p "${v4%/*}" "${v6%/*}"
{
	echo '*filter'
	echo ':INPUT DROP [0:0]'; echo ':FORWARD DROP [0:0]'; echo ':OUTPUT ACCEPT [0:0]'
	echo '-A INPUT -i lo -j ACCEPT'
	echo '-A INPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT'
	echo '-A INPUT -m conntrack --ctstate INVALID -j DROP'
	echo '-A INPUT -p icmp -j ACCEPT'
	echo '-A INPUT -i usb0 -p tcp --dport 22 -j ACCEPT'
	echo '-A INPUT -i usb0 -p udp --dport 67 -j ACCEPT'
	for n in ${FW_SSH_FROM:-}; do echo "-A INPUT -s $n -p tcp --dport 22 -j ACCEPT"; done
	echo '-A INPUT -p udp --sport 67 --dport 68 -j ACCEPT'
	for n in ${FW_LAN:-}; do
		echo "-A INPUT -s $n -p udp --dport 5353 -j ACCEPT"
		echo "-A INPUT -s $n -p udp --dport 27031:27036 -j ACCEPT"
		echo "-A INPUT -s $n -p tcp --dport 27036:27037 -j ACCEPT"
	done
	echo 'COMMIT'
} > $v4
{
	echo '*filter'
	echo ':INPUT DROP [0:0]'; echo ':FORWARD DROP [0:0]'; echo ':OUTPUT ACCEPT [0:0]'
	echo '-A INPUT -i lo -j ACCEPT'
	echo '-A INPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT'
	echo '-A INPUT -m conntrack --ctstate INVALID -j DROP'
	echo '-A INPUT -p ipv6-icmp -j ACCEPT'
	echo '-A INPUT -s fe80::/10 -p udp --sport 547 --dport 546 -j ACCEPT'
	echo '-A INPUT -s fe80::/10 -p udp --dport 5353 -j ACCEPT'
	echo 'COMMIT'
} > $v6
chmod 0600 $v4 $v6
for s in iptables ip6tables; do
	# do not save on stop: keep the generated rules, not whatever other services added at runtime
	sed -i 's/^#\?SAVE_ON_STOP=.*/SAVE_ON_STOP="no"/' /etc/conf.d/$s
	grep -q '^SAVE_ON_STOP=' /etc/conf.d/$s || echo 'SAVE_ON_STOP="no"' >> /etc/conf.d/$s
	rc-update add $s boot >/dev/null
done

# --- SDDM autologin into Plasma X11
mkdir -p /etc/sddm.conf.d
cat > /etc/sddm.conf.d/10-switch.conf <<SD
[Autologin]
User=$U
Session=plasmax11
Relogin=true

[General]
DisplayServer=x11
InputMethod=
SD
usermod -aG video sddm 2>/dev/null || true

# --- OpenRC services
for s in nv nvzram; do rc-update add $s boot >/dev/null; done
for s in dbus elogind NetworkManager sshd bluetooth joycond nvpmodel nvphs chronyd display-manager usb-net \
         fstrim-weekly wifi-regdom switch-power-profile; do
	rc-update add $s default >/dev/null 2>&1 || echo "no such service: $s"
done
rc-update del dhcpcd default >/dev/null 2>&1 || true
rc-update del switch-diag default >/dev/null 2>&1 || true   # diagnostics for first boots; enable manually if needed
echo OK
