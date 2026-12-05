#!/bin/bash
# Safely unpack ONE binpkg image (image.tar.zst from stdin) into the Switch root.
# After unpacking, checks permissions of /, /usr, /usr/bin, /usr/lib, /usr/lib64 (755) and the merged-usr links; fixes them if broken.
# Run on the Switch: ... | bash safe-extract.sh   (needs root; privilege command in R below)
# privilege command; set SUDO=sudo or SUDO=doas (default doas)
R="${SUDO:-doas}"
zstd -dc | $R tar -x -C / --strip-components=1 --keep-directory-symlink --no-overwrite-dir
rc=$?
bad=0
for d in / /usr /usr/bin /usr/lib /usr/lib64 /usr/share /etc /opt; do
	[ -d "$d" ] || continue
	m=$(stat -c %a "$d")
	if [ "$m" != 755 ]; then echo "FIXING permissions of $d: $m → 755"; $R chmod 755 "$d"; bad=1; fi
done
for l in /bin:usr/bin /sbin:usr/bin /lib:usr/lib /lib64:usr/lib64 /usr/sbin:bin; do
	p=${l%%:*}; t=${l#*:}
	[ "$(readlink "$p")" = "$t" ] || { echo "WARNING: $p is not a link to $t"; bad=1; }
done
$R ldconfig
echo "tar_rc=$rc perms_fixed=$bad"
