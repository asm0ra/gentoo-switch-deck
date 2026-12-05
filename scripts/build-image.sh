#!/bin/bash
# Build the Switch root filesystem image on the build host (root):  scripts/build-image.sh
#   1) syncs this repo's overlay and rootfs files into the chroot,
#   2) builds/updates @world and @switch (CMake workaround for qemu-user, see scripts/emerge-cmake.sh),
#   3) configures the root (rootfs/rootfs-config.sh with your config.sh),
#   4) packs it with a DEVICE make.conf (no distcc, -j4) into $BUILD_OUT/switch-gentoo-root.tar.zst.
# First-time chroot setup (stage3, portage config, binhost) is described in docs/BUILD.md.
# The image contains NVIDIA proprietary files: build it for yourself, do not redistribute it.
set -euo pipefail
REPO=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
# shellcheck source=/dev/null
. "$REPO/config.sh"
R=${BUILD_ROOT:-}; OUT=${BUILD_OUT:-}
[[ -n $R && $R != / && -n $OUT && $OUT != / ]] || { echo "BUILD_ROOT and BUILD_OUT in config.sh must be set and must not be /"; exit 1; }
[[ $(id -u) == 0 ]] || { echo "run as root"; exit 1; }
"$REPO/scripts/switch-chroot.sh" mount
in_chroot() { chroot "$R" /bin/bash -lc "$*"; }
# a previous run killed while packing leaves the device make.conf in place: put the builder one back first
[[ -f $R/etc/portage/make.conf.builder ]] && { cp "$R/etc/portage/make.conf.builder" "$R/etc/portage/make.conf"; rm -f "$R/etc/portage/make.conf.builder"; }

echo "== 1/4 sync overlay and rootfs files"
mkdir -p "$R/var/db/repos/switch-local"
rsync -a --delete "$REPO/overlay/" "$R/var/db/repos/switch-local/"
rm -rf "$R/root/switch-files"; mkdir -p "$R/root/switch-files"
cp -a "$REPO/rootfs/files/." "$R/root/switch-files/"
cp "$REPO/config.sh" "$R/root/switch-files/config.sh"
install -m 0644 "$REPO/rootfs/rootfs-config.sh" "$R/root/rootfs-config.sh"
install -m 0755 "$REPO/scripts/emerge-cmake.sh" "$R/root/emerge-cmake.sh"

echo "== 2/4 packages (@world @switch)"
in_chroot /root/emerge-cmake.sh -uDN --with-bdeps=y --jobs=1 @world @switch

echo "== 3/4 configure the root"
in_chroot bash /root/rootfs-config.sh

echo "== 4/4 pack"
P=$R/etc/portage
# the builder make.conf is kept inside the chroot, so an interrupted run never loses it
[[ -f $P/make.conf.builder ]] || cp "$P/make.conf" "$P/make.conf.builder"
restore() { cp "$P/make.conf.builder" "$P/make.conf" && rm -f "$P/make.conf.builder"; }
trap restore EXIT
sed -e 's/^FEATURES=.*/FEATURES="buildpkg parallel-fetch"/' -e 's/^MAKEOPTS=.*/MAKEOPTS="-j4"/' \
    -e 's/^EMERGE_DEFAULT_OPTS=.*/EMERGE_DEFAULT_OPTS="--jobs=1"/' -e '/^DISTCC_/d' \
    "$P/make.conf.builder" > "$P/make.conf"
"$REPO/scripts/switch-chroot.sh" umount
: > "$R/etc/resolv.conf"        # NetworkManager writes it on the device; do not ship the build host's resolvers
mkdir -p "$OUT"
tar -C "$R" --numeric-owner --xattrs --xattrs-include='*' -cpf - \
	--exclude=./proc/'*' --exclude=./sys/'*' --exclude=./dev/'*' --exclude=./run/'*' --exclude=./tmp/'*' \
	--exclude=./var/tmp/portage --exclude=./var/cache/binpkgs --exclude=./var/cache/binhost --exclude=./var/cache/distfiles \
	--exclude=./var/db/repos --exclude=./usr/bin/qemu-aarch64 --exclude=./root/switch-files --exclude=./root/'*.sh' \
	--exclude=./etc/portage/make.conf.builder --exclude=./var/log/'*' . | zstd -T0 -10 -q > "$OUT/switch-gentoo-root.tar.zst.new"
mv "$OUT/switch-gentoo-root.tar.zst.new" "$OUT/switch-gentoo-root.tar.zst"
( cd "$OUT" && sha256sum switch-gentoo-root.tar.zst > switch-gentoo-root.tar.zst.sha256 )
ls -la "$OUT"
echo "DONE: copy $OUT/switch-gentoo-root.tar.zst(.sha256) to the PC (IMAGE in config.sh)"
