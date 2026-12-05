# Userspace part of the NVIDIA L4T 32.7.4 driver for Nintendo Switch: files from switchroot packages (theofficialgman/l4t-debs).
# Paths as in Ubuntu (/usr/lib/aarch64-linux-gnu/tegra*): some paths are hardcoded by NVIDIA (libv4l plugins, nvidia.json).
EAPI=8

inherit multilib unpacker

DESCRIPTION="NVIDIA L4T ${PV} userspace (GL/EGL/Vulkan, X driver, multimedia) for Nintendo Switch"
HOMEPAGE="https://github.com/theofficialgman/l4t-debs"
BV="${PV}-20230608212426"
B="https://theofficialgman.github.io/l4t-debs/pool/noble-32-7/main-32-7/n"
SRC_URI="
	${B}/nvidia-l4t-core/nvidia-l4t-core_${BV}_arm64.deb
	${B}/nvidia-l4t-3d-core/nvidia-l4t-3d-core_${BV}_arm64.deb
	${B}/nvidia-l4t-multimedia/nvidia-l4t-multimedia_${BV}_arm64.deb
	${B}/nvidia-l4t-multimedia-utils/nvidia-l4t-multimedia-utils_${BV}_arm64.deb
	${B}/nvidia-l4t-cuda/nvidia-l4t-cuda_${BV}_arm64.deb
	${B}/nvidia-l4t-firmware/nvidia-l4t-firmware_${BV}_arm64.deb
	${B}/nvidia-l4t-x11/nvidia-l4t-x11_${BV}_arm64.deb
	${B}/nvidia-bsp-32-7/nvidia-bsp-32-7_1.0-10_all.deb
"
S="${WORKDIR}"

LICENSE="NVIDIA-r2"
SLOT="0"
KEYWORDS="~arm64"
RESTRICT="bindist mirror strip"

RDEPEND="
	media-libs/libglvnd[X]
	media-libs/vulkan-loader
	x11-base/xorg-server
"

BDEPEND="dev-util/patchelf"

QA_PREBUILT="*"

src_install() {
	local L=usr/lib/aarch64-linux-gnu
	# we do not install NVIDIA's own Vulkan loader: media-libs/vulkan-loader is used
	rm -f ${L}/tegra/libvulkan.so* ${L}/libvulkan.so* || die
	rm -rf usr/share/doc etc/dpkg || die

	# NVIDIA's libdrm (nvdc) and libgbm have the SONAMEs of the system libdrm.so.2/libgbm.so.1 and, via ld.so.conf,
	# override them: kwin_x11 crashes (drmSyncobjEventfd, gbm_bo_get_fd_for_plane), giving a black screen with a
	# KDE gear icon. We rename them and change the SONAME, and point libnvgbm at libdrm_nvdc.
	rm -f ${L}/tegra/libgbm.so.1 || die
	mv ${L}/tegra/libdrm.so.2 ${L}/tegra/libdrm_nvdc.so || die
	ln -sf tegra/libdrm_nvdc.so ${L}/libdrm_nvdc.so || die   # in the .deb it pointed to tegra/libdrm.so.2
	patchelf --set-soname libdrm_nvdc.so ${L}/tegra/libdrm_nvdc.so || die
	patchelf --set-soname libnvgbm.so ${L}/tegra/libnvgbm.so || die
	patchelf --replace-needed libdrm.so.2 libdrm_nvdc.so ${L}/tegra/libnvgbm.so || die

	dodir /usr/lib/aarch64-linux-gnu
	cp -a ${L}/. "${ED}/${L}/" || die

	# X: modules to the Gentoo path
	insinto /usr/$(get_libdir)/xorg/modules/drivers
	doins usr/lib/xorg/modules/drivers/nvidia_drv.so
	insinto /usr/$(get_libdir)/xorg/modules/extensions
	doins usr/lib/xorg/modules/extensions/libglxserver_nvidia.so
	insinto /etc/X11
	newins etc/X11/xorg.conf xorg.conf.l4t-example

	# GLVND and Vulkan ICD
	insinto /usr/share/glvnd/egl_vendor.d
	newins ${L}/tegra-egl/nvidia.json 10_nvidia.json
	insinto /etc/vulkan/icd.d
	newins ${L}/tegra/nvidia_icd.json nvidia_icd.json

	# GPU/video firmware
	insinto /lib/firmware
	doins -r lib/firmware/tegra21x
	# nvgpu looks for firmware in gm20b/: links to all tegra21x files, as in Ubuntu (without them the GPU does not start,
	# and nvpmodel and X hang/crash; verified on hardware)
	local f
	for f in lib/firmware/tegra21x/*; do
		dosym ../tegra21x/${f##*/} /lib/firmware/gm20b/${f##*/}
	done
	dosym ../tegra21x/nv_acr_ucode_prod.bin /lib/firmware/gm20b/acr_ucode.bin

	dosbin usr/sbin/nvphsd
	[[ -e usr/sbin/brcm_patchram_plus ]] && dosbin usr/sbin/brcm_patchram_plus
	insinto /etc
	doins etc/nv_tegra_release

	# NVIDIA libraries before the system ones (as in Ubuntu: libv4l2.so.0 = libnvv4l2 with nvvideocodec plugins)
	insinto /etc/ld.so.conf.d
	newins - 00-nvidia-tegra.conf <<-EOT
		/usr/lib/aarch64-linux-gnu/tegra
		/usr/lib/aarch64-linux-gnu/tegra-egl
		/usr/lib/aarch64-linux-gnu
	EOT
}
