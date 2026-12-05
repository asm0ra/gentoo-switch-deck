#!/bin/bash
# emerge inside the Switch chroot, working around a CMake failure under qemu-user: find_package sometimes "does not see" subdirectories
# of /usr/lib64/cmake/<Pkg> (qtdeclarative and kwin failed this way); we pass explicit <Pkg>_DIR for all CMake packages.
# Usage (in the chroot): /root/emerge-cmake.sh <emerge arguments>
A=""
for d in /usr/lib64/cmake/*/; do
	n=$(basename "$d")
	case "$n" in *[!A-Za-z0-9_]*) continue;; esac
	if ls "$d"*Config.cmake >/dev/null 2>&1 || ls "$d"*-config.cmake >/dev/null 2>&1; then
		A="$A -D${n}_DIR=${d%/}"
	fi
done
export MYCMAKEARGS="$A"
export FEATURES="${FEATURES:-} -sandbox -usersandbox"
exec emerge "$@"
