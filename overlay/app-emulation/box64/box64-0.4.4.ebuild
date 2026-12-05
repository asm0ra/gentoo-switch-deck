# box64 build for Nintendo Switch (Tegra X1): TEGRAX1 + BOX32 (32-bit part of Steam). Based on guru box64-0.3.0-r1.
EAPI=8

inherit cmake toolchain-funcs

DESCRIPTION="Linux Userspace x86_64 Emulator with a twist (Tegra X1 build)"
HOMEPAGE="https://box86.org"
SRC_URI="https://github.com/ptitSeb/${PN}/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~arm64"

src_configure() {
	local -a mycmakeargs=(
		-DNOGIT=1
		-DARM64=1
		-DARM_DYNAREC=1
		-DTEGRAX1=1
		-DBOX32=ON
		-DBOX32_BINFMT=ON
	)
	cmake_src_configure
}

src_install() {
	cmake_src_install
	dostrip -x "usr/lib/x86_64-linux-gnu/*" "usr/lib/i386-linux-gnu/*"
}
