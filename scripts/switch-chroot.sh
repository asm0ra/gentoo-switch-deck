#!/bin/bash
# switch-chroot.sh mount|umount|run "command" — enter the arm64 Switch chroot on an x86_64 build host (root).
# Needs qemu-user static with binfmt_misc registration for aarch64 (see docs/BUILD.md).
# Bind mounts use --make-rslave: without it `umount -R` would also unmount the host's /dev, /sys, /run.
set -euo pipefail
REPO=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
# shellcheck source=/dev/null
. "$REPO/config.sh"
R=${BUILD_ROOT:-}
[[ -n $R && $R != / ]] || { echo "BUILD_ROOT in config.sh must be set and must not be /"; exit 1; }
[[ -x $R/bin/bash ]] || { echo "no chroot at $R (BUILD_ROOT in config.sh)"; exit 1; }
# NOTE: run "$0 umount" before deleting BUILD_ROOT — /dev, /sys, /run (and distfiles read-write) are bound inside it

do_mount() {
	[[ -e /proc/sys/fs/binfmt_misc/qemu-aarch64 ]] || { echo "binfmt for qemu-aarch64 is not registered"; exit 1; }
	mountpoint -q $R/proc || mount -t proc proc $R/proc
	for d in sys dev run; do
		mountpoint -q $R/$d || { mount --rbind /$d $R/$d; mount --make-rslave $R/$d; }
	done
	# optional (SHARE_HOST_REPOS=yes on a Gentoo host): reuse the host's gentoo/guru trees read-only and its distfiles;
	# then do not sync those repos inside the chroot
	[[ ${SHARE_HOST_REPOS:-no} == yes ]] || { cp -L /etc/resolv.conf $R/etc/resolv.conf; return 0; }
	for d in gentoo guru; do
		[[ -d /var/db/repos/$d/profiles ]] || continue
		mkdir -p $R/var/db/repos/$d
		mountpoint -q $R/var/db/repos/$d || { mount --bind /var/db/repos/$d $R/var/db/repos/$d; mount -o remount,bind,ro $R/var/db/repos/$d; }
	done
	if [[ -d /var/cache/distfiles ]]; then
		mkdir -p $R/var/cache/distfiles
		mountpoint -q $R/var/cache/distfiles || mount --bind /var/cache/distfiles $R/var/cache/distfiles
	fi
	cp -L /etc/resolv.conf $R/etc/resolv.conf
}

do_umount() {
	for m in var/cache/distfiles var/db/repos/guru var/db/repos/gentoo run dev sys proc; do
		mountpoint -q $R/$m && umount -R $R/$m || true
	done
}

case ${1:-} in
	mount)  do_mount ;;
	umount) do_umount ;;
	run)    do_mount; shift; chroot $R /bin/bash -lc "$*" ;;
	*)      echo "usage: $0 mount|umount|run \"command\""; exit 1 ;;
esac
