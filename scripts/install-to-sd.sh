#!/bin/bash
# Install gentoo-switch-deck onto the Switch SD card, replacing a switchroot L4T Ubuntu root partition (run as root on a PC):
#   scripts/install-to-sd.sh /dev/sdX
# Before: hekate -> Tools -> USB Tools -> SD Card (USB mass storage), Switch connected to the PC by USB.
# What it does:
#   1) from the old root (p2, switchroot Ubuntu "SWR-NOB" or an earlier gentoo-switch-deck "SWR-GEN") saves the user's
#      password hash, SSH host keys, NetworkManager profiles and the home directory;
#   2) formats p2 as ext4 labelled SWR-GEN and unpacks the image;
#   3) on p1 (FAT) creates switchroot/gentoo + bootloader/ini/L4T-gentoo.ini (text boot, rotated console).
# The SD layout must be the switchroot one: p1 FAT "SWITCH SD", p2 Linux root. Other partitions (e.g. emuMMC) are not touched.
set -euo pipefail
REPO=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
# shellcheck source=/dev/null
. "$REPO/config.sh"
DEV=${1:-}
U=$SWITCH_USER
# user name on the OLD system whose password/home are migrated: MIGRATE_USER=<name>, or MIGRATE_USER=none to skip
OLD_USER=${MIGRATE_USER:-$SWITCH_USER}
[[ $IMAGE == /* ]] || IMAGE=$REPO/$IMAGE
WORK=$WORK_DIR/migrate
MNT=/mnt/switch-sd

die() { echo "ERROR: $*" >&2; exit 1; }
cleanup() { for m in $MNT/old $MNT/new $MNT/fat; do mountpoint -q $m && umount $m; done; true; }
trap cleanup EXIT
[[ $(id -u) == 0 ]] || die "run as root"
[[ -b $DEV ]] || die "usage: $0 /dev/sdX   (find it with: lsblk -o NAME,SIZE,LABEL,FSTYPE)"
[[ -f $IMAGE ]] || die "no image $IMAGE (IMAGE in config.sh)"
[[ -n ${WORK_DIR:-} && $WORK_DIR != / ]] || die "WORK_DIR is not set in config.sh"
( cd "$(dirname "$IMAGE")" && sha256sum -c --quiet "$(basename "$IMAGE").sha256" ) || die "image checksum mismatch"

P1=${DEV}1; P2=${DEV}2
[[ $DEV == *[0-9] ]] && { P1=${DEV}p1; P2=${DEV}p2; }    # /dev/mmcblk0 -> /dev/mmcblk0p1
for p in $P1 $P2; do [[ -b $p ]] || die "no partition $p — is this the Switch SD card?"; done
L1=$(blkid -o value -s LABEL $P1 || true); T1=$(blkid -o value -s TYPE $P1 || true)
L2=$(blkid -o value -s LABEL $P2 || true); T2=$(blkid -o value -s TYPE $P2 || true)
[[ $T1 == vfat && $L1 == "SWITCH SD" ]] || die "$P1 is not the FAT partition \"SWITCH SD\" (found: $T1 \"$L1\")"
[[ $T2 == ext4 && ( $L2 == SWR-NOB || $L2 == SWR-GEN ) ]] || die "$P2 is not a switchroot root partition (found: $T2 \"$L2\")"
[[ -z $(lsblk -nro MOUNTPOINT "$DEV" | tr -d '[:space:]') ]] || die "partitions of $DEV are mounted — unmount them first"

# --- check what can be migrated BEFORE anything is erased
mkdir -p $MNT/old $MNT/new $MNT/fat
mount -o ro $P2 $MNT/old
if [[ $OLD_USER != none && ! -d $MNT/old/home/$OLD_USER ]]; then
	echo "Users on the old system: $(ls $MNT/old/home | tr '\n' ' ')"
	die "no /home/$OLD_USER on $P2. Re-run with MIGRATE_USER=<old user> (password and home are migrated to $U) or MIGRATE_USER=none"
fi
OLD_HASH=""
[[ $OLD_USER != none ]] && OLD_HASH=$(awk -F: -v u="$OLD_USER" '$1==u{print $2}' $MNT/old/etc/shadow)
umount $MNT/old
# a usable password for $U is required: doas asks for it, SSH is key-only, root is locked
NEW_HASH=${SWITCH_PASSWORD_HASH:-}
case $OLD_HASH in ''|'!'*|'*'*) ;; *) [[ -z $NEW_HASH ]] && NEW_HASH=$OLD_HASH ;; esac
if [[ -z $NEW_HASH ]]; then
	command -v openssl >/dev/null || die "no password to migrate and no openssl to create one: set SWITCH_PASSWORD_HASH in config.sh"
	read -rsp "Password for $U on the Switch: " p1; echo; read -rsp "Repeat: " p2; echo
	[[ -n $p1 && $p1 == "$p2" ]] || die "passwords do not match"
	NEW_HASH=$(printf '%s' "$p1" | openssl passwd -6 -stdin); unset p1 p2
fi

echo "Disk: $DEV  $(lsblk -dno SIZE,MODEL $DEV)"
lsblk -o NAME,SIZE,FSTYPE,LABEL $DEV
echo
echo "Migrated to user $U: $([[ $OLD_USER == none ]] && echo "nothing from a user (MIGRATE_USER=none)" || echo "password and home of $OLD_USER"); SSH host keys, Wi-Fi profiles."
echo "$P2 ($L2, $(lsblk -dno SIZE $P2)) will be ERASED. On $P1 only switchroot/ and bootloader/ini/ are changed."
read -rp "Type YES to continue: " a; [[ $a == YES ]] || die "cancelled"

rm -rf "$WORK"; install -d -m700 "$WORK"     # no stale data from an earlier run
printf '%s\n' "$NEW_HASH" > "$WORK/hash"; chmod 600 "$WORK/hash"

echo "== 1/4 saving from the old system: SSH host keys, Wi-Fi, home"
mount -o ro $P2 $MNT/old
O=$MNT/old
mkdir -p "$WORK/ssh" "$WORK/nm"
cp -a $O/etc/ssh/ssh_host_* "$WORK/ssh/" 2>/dev/null || echo "  ! no SSH host keys"
cp -a $O/etc/NetworkManager/system-connections/. "$WORK/nm/" 2>/dev/null || echo "  ! no NetworkManager profiles"
if [[ $OLD_USER != none && -d $O/home/$OLD_USER ]]; then
	echo "  home (without .cache and installed Steam games): $(du -sh --exclude=.cache --exclude=steamapps $O/home/$OLD_USER 2>/dev/null | cut -f1)"
	# Steam games are skipped to save time/space; Steam tools in steamapps/common (Proton, runtimes) are skipped too —
	# Steam re-downloads them, see docs/TROUBLESHOOTING.md if games fail with "pv-locale-gen"/missing files.
	rsync -aHAX --numeric-ids --delete \
		--exclude=/.cache/ --exclude='/.local/share/Steam/steamapps/common/' \
		--exclude='/.local/share/Steam/steamapps/downloading/' --exclude='/.local/share/Steam/steamapps/shadercache/' \
		$O/home/$OLD_USER/ "$WORK/home/"
fi
umount $MNT/old

echo "== 2/4 formatting $P2 (ext4, label SWR-GEN) and unpacking"
# kernel 4.9 cannot mount ext4 with orphan_file (e2fsprogs >= 1.47 enables it by default; older ones do not know the option)
if mkfs.ext4 -V 2>&1 | grep -qE '1\.(4[7-9]|[5-9][0-9])'; then
	mkfs.ext4 -q -F -L SWR-GEN -O ^orphan_file $P2
else
	mkfs.ext4 -q -F -L SWR-GEN $P2
fi
mount $P2 $MNT/new
N=$MNT/new
zstd -dc "$IMAGE" | tar -xpf - --numeric-owner --xattrs --xattrs-include='*' -C $N
echo > $N/etc/.resized          # the switchroot initramfs must not run its old resize2fs
mkdir -p $N/var/lib/nvpmodel

echo "== 3/4 restoring password, keys, Wi-Fi, home"
if [[ -s $WORK/hash ]]; then
	H=$(cat "$WORK/hash")
	awk -F: -v OFS=: -v u="$U" -v h="$H" '$1==u{$2=h}1' $N/etc/shadow > $N/etc/shadow.new
	cat $N/etc/shadow.new > $N/etc/shadow; rm $N/etc/shadow.new
fi
if ls "$WORK"/ssh/ssh_host_* >/dev/null 2>&1; then
	cp -a "$WORK"/ssh/ssh_host_* $N/etc/ssh/; chown 0:0 $N/etc/ssh/ssh_host_*
	chmod 600 $N/etc/ssh/ssh_host_*_key; chmod 644 $N/etc/ssh/ssh_host_*_key.pub
fi
mkdir -p $N/etc/NetworkManager/system-connections
cp -a "$WORK/nm/." $N/etc/NetworkManager/system-connections/
chown -R 0:0 $N/etc/NetworkManager/system-connections; chmod 600 $N/etc/NetworkManager/system-connections/* 2>/dev/null || true
if [[ -d $WORK/home ]]; then
	[[ -f $N/home/$U/.ssh/authorized_keys ]] && cp -a $N/home/$U/.ssh/authorized_keys "$WORK/authorized_keys.image"
	rsync -aHAX --numeric-ids "$WORK/home/" $N/home/$U/
	if [[ -f $WORK/authorized_keys.image ]]; then
		grep -qxFf "$WORK/authorized_keys.image" $N/home/$U/.ssh/authorized_keys 2>/dev/null || cat "$WORK/authorized_keys.image" >> $N/home/$U/.ssh/authorized_keys
	fi
fi
chown -R "$SWITCH_UID:$SWITCH_UID" $N/home/$U
umount $N

echo "== 4/4 hekate boot files"
mount $P1 $MNT/fat
F=$MNT/fat
mount -o ro $P2 $MNT/new
mkdir -p $F/switchroot/gentoo
cp $MNT/new/opt/switchroot/bootstack/{bl31.bin,bl33.bin,boot.scr,initramfs,nx-plat.dtimg,uImage} $F/switchroot/gentoo/
umount $MNT/new
cp "$REPO"/boot/bootlogo.bmp "$REPO"/boot/icon.bmp $F/switchroot/gentoo/
# text boot instead of the switchroot splash: ply-image in the initramfs -> lines on the console
cp $F/switchroot/gentoo/initramfs $F/switchroot/gentoo/initramfs.switchroot
python3 -I "$REPO/boot/make-text-initramfs.py" $F/switchroot/gentoo/initramfs.switchroot "$REPO/boot/ply-image-text" $F/switchroot/gentoo/initramfs
cat > $F/bootloader/ini/L4T-gentoo.ini <<'INI'
[L4T Gentoo]
l4t=1
boot_prefixes=/switchroot/gentoo/
id=SWR-GEN
r2p_action=self
icon=switchroot/gentoo/icon.bmp
logopath=switchroot/gentoo/bootlogo.bmp
fbconsole=0
bootargs_extra=fbcon=rotate:3
INI
# the replaced switchroot Ubuntu Noble root is gone, so its menu entry and boot files are useless now
if [[ $L2 == SWR-NOB ]]; then
	rm -f $F/bootloader/ini/L4T-noble.ini
	rm -rf $F/switchroot/ubuntu-noble $F/switchroot/install
fi
sync
umount $F
rmdir $MNT/old $MNT/new $MNT/fat $MNT 2>/dev/null || true

echo
echo "DONE. Unplug USB, in hekate: Close -> Launch -> \"L4T Gentoo\"."
echo "Joy-Con over Bluetooth: once, in hekate -> Tools -> \"Dump Joy-Con BT\" (with the Joy-Con attached), then boot Gentoo."
echo "Migrated data is kept in $WORK — delete it after checking: rm -rf $WORK"
