# switchroot glue for Nintendo Switch on Gentoo/OpenRC: hekate boot files (bootstack),
# 4.9.140-l4t kernel modules, nvpmodel, NVIDIA scripts (nv.sh, zram), X config, joystick-mouse, flatpak-GL.
# Source: switchroot packages for Ubuntu Noble (theofficialgman/l4t-debs), as on a working Ubuntu.
EAPI=8

inherit unpacker udev

DESCRIPTION="switchroot board support (bootstack, kernel modules, NVIDIA init) for Nintendo Switch"
HOMEPAGE="https://github.com/theofficialgman/l4t-debs https://wiki.switchroot.org"
P0="https://theofficialgman.github.io/l4t-debs/pool"
NV="32.7.4-20230608212426"
# order matters: unpacked one by one, switch-bsp last (its nv.sh overrides NVIDIA's)
SRC_URI="
	${P0}/noble-32-7/main-32-7/n/nvidia-l4t-init/nvidia-l4t-init_${NV}_arm64.deb
	${P0}/noble-32-7/main-32-7/n/nvidia-l4t-configs/nvidia-l4t-configs_${NV}_arm64.deb
	${P0}/noble-32-7/main-32-7/n/nvidia-l4t-firmware/nvidia-l4t-firmware_${NV}_arm64.deb
	${P0}/noble/main/s/switch-joystick-mouse/switch-joystick-mouse_1.2-1_all.deb
	${P0}/noble-32-7/main-32-7/s/switch-flatpak-32-7/switch-flatpak-32-7_1.0-3_arm64.deb
	${P0}/noble/s/switch-alsa-ucm2/switch-alsa-ucm2_1.0-1+24.04_all.deb
	${P0}/noble/s/switch-bsp/switch-bsp_5.1.2-34+24.04_all.deb
"
S="${WORKDIR}"

LICENSE="NVIDIA-r2 GPL-2"
SLOT="0"
KEYWORDS="~arm64"
RESTRICT="bindist mirror strip"

RDEPEND="
	x11-drivers/nvidia-l4t-bin
	sys-libs/switch-l4t-configs[-X,-brcm]
	x11-drivers/xf86-input-joystick
	sys-apps/util-linux
	net-dns/dnsmasq
"

QA_PREBUILT="*"

src_prepare() {
	default
	# no dpkg: the architecture is fixed
	sed -i 's|`/usr/bin/dpkg --print-architecture`|arm64|' etc/systemd/nv.sh || die
	grep -q 'ARCH=arm64' etc/systemd/nv.sh || die "nv.sh: dpkg replacement failed"
	# Bluetooth: udev called systemctl, but we use OpenRC
	sed -i 's|/bin/systemctl start nvwifibt.service|/sbin/rc-service --ifexists nvwifibt start|; s|/bin/systemctl stop nvwifibt.service|/sbin/rc-service --ifexists nvwifibt stop|' \
		etc/udev/rules.d/99-nv-wifibt.rules || die
	grep -q systemctl etc/udev/rules.d/99-nv-wifibt.rules && die "99-nv-wifibt: systemctl is still present"
	# pre.sh calls a nonexistent function stop on error
	sed -i 's|^\(\s*\)stop$|\1:|' etc/systemd/nvwifibt-pre.sh || die
}

src_install() {
	# --- hekate boot: puts the install script on the SD card; only a copy here
	insinto /opt/switchroot
	doins -r opt/switchroot/bootstack
	doins opt/switchroot/bootloader.bin

	# --- 4.9.140-l4t kernel modules and firmware (lib/firmware, incl. brcm nvram), the same ones switchroot installs for this uImage
	mkdir -p "${ED}"/lib || die
	tar -xzf opt/switchroot/modules.tar.gz -C "${ED}"/lib || die
	rm -f "${ED}"/lib/modules/*/{build,source} || die

	# --- configs and scripts (switch-bsp on top of nvidia-l4t-init, as in Ubuntu)
	insinto /etc
	doins -r etc/nvpmodel
	doins etc/nvphsd.conf etc/nvphsd_common.conf etc/enctune.conf etc/suspend-modules.conf \
		etc/switchroot_version.conf etc/asound.conf.tegrahda etc/asound.conf.tegrasndt210ref
	insinto /etc/systemd
	doins etc/systemd/nv.sh etc/systemd/nvfb.sh etc/systemd/nvfb-early.sh \
		etc/systemd/nv-late-init.sh etc/systemd/nvzramconfig.sh \
		etc/systemd/nvwifibt.sh etc/systemd/nvwifibt-pre.sh
	fperms 0755 /etc/systemd/{nv,nvfb,nvfb-early,nv-late-init,nvzramconfig,nvwifibt,nvwifibt-pre}.sh
	insinto /etc/sysctl.d
	doins etc/sysctl.d/90-tegra-settings.conf
	insinto /etc/modprobe.d
	doins etc/modprobe.d/bcmdhd.conf etc/modprobe.d/tegra-udrm.conf
	insinto /etc/modules-load.d
	doins etc/modules-load.d/nv.conf
	udev_dorules "${FILESDIR}"/69-nvidia-seat.rules
	udev_dorules etc/udev/rules.d/{90-alsa-asound-tegra,91-xorg-conf-tegra,92-hdmi-audio-tegra,99-nv-wifibt,99-tegra-devices,99-tegra-mmc-ra}.rules

	dosbin usr/sbin/nvpmodel
	dobin usr/bin/tegrastats usr/bin/jetson_clocks

	# --- X: switchroot config (DSI-0 1280x720, dock DP-0 via dock-hotplug)
	insinto /etc/X11
	doins etc/X11/xorg.conf
	insinto /etc/X11/xorg.conf.d
	doins etc/X11/xorg.conf.d/10-monitor.conf
	insinto /usr/share/X11/xorg.conf.d
	doins usr/share/X11/xorg.conf.d/50-joystick.conf usr/share/X11/xorg.conf.d/51-joystick-others.conf

	# --- audio: switchroot UCM profile (rt5650 "HiFi": speaker/headphones/microphone).
	# New alsa-lib (1.2.16) looks it up via conf.d/<driver>/<card name>.conf; the old layout from
	# switch-l4t-configs[alsa] is not found, and PipeWire only offers "stereo-fallback" with no sound.
	insinto /usr/share/alsa/ucm2/Tegra
	doins -r usr/share/alsa/ucm2/Tegra/tegra-snd-t210ref-mobile-rt565x   # tegra-hda (dock HDMI) is in alsa-ucm-conf
	dosym ../../Tegra/tegra-snd-t210ref-mobile-rt565x/tegra-snd-t210ref-mobile-rt565x.conf \
		/usr/share/alsa/ucm2/conf.d/tegra-snd-t210r/tegra-snd-t210ref-mobile-rt565x.conf
	insinto /usr/share/wireplumber/wireplumber.conf.d
	doins "${FILESDIR}"/51-switch-alsa.conf

	# --- flatpak: NVIDIA 32.7.4 GL extension (installed on first run, see elog)
	insinto /opt/switchroot/flatpak
	doins opt/switchroot/flatpak/*.flatpak
	insinto /etc/profile.d
	doins etc/profile.d/flatpak_tegra.sh

	keepdir /var/lib/nvpmodel

	# --- OpenRC
	newinitd "${FILESDIR}"/nv.initd nv
	newinitd "${FILESDIR}"/nvpmodel.initd nvpmodel
	newinitd "${FILESDIR}"/nvzram.initd nvzram
	newinitd "${FILESDIR}"/nvphs.initd nvphs
	newinitd "${FILESDIR}"/nvwifibt.initd nvwifibt
	newinitd "${FILESDIR}"/usb-net.initd usb-net
	newinitd "${FILESDIR}"/switch-diag.initd switch-diag
}

pkg_postinst() {
	udev_reload
	elog "Services: rc-update add nv boot; rc-update add nvpmodel default; rc-update add nvzram boot; rc-update add nvphs default; nvwifibt is started by udev (rfkill bluedroid_pm)"
	elog "Flatpak GL NVIDIA: flatpak install --system /opt/switchroot/flatpak/org.freedesktop.Platform.GL.nvidia-tegra-32-7-4.flatpak"
}
