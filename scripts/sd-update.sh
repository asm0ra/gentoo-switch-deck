#!/bin/bash
# Update an installed gentoo-switch-deck SD card from a fresh image WITHOUT reinstalling (SD in USB mass storage mode, root):
#   scripts/sd-update.sh /dev/sdX
# Unpacks the image to a temp dir on the PC and rsyncs only the changes to the SD root.
# Keeps: /home, /root, passwords and accounts (passwd/group/shadow, doas.conf), SSH host keys, Wi-Fi profiles,
# logs and service state. Other partitions are not touched.
set -euo pipefail
REPO=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
# shellcheck source=/dev/null
. "$REPO/config.sh"
DEV=${1:?usage: $0 /dev/sdX}
[[ $IMAGE == /* ]] || IMAGE=$REPO/$IMAGE
[[ -n ${WORK_DIR:-} && $WORK_DIR != / ]] || { echo "WORK_DIR is not set in config.sh"; exit 1; }
ST=$WORK_DIR/stage; M=/mnt/switch-upd
[[ $(id -u) == 0 ]] || { echo "run as root"; exit 1; }
[[ -b $DEV ]] || { echo "not a block device: $DEV"; exit 1; }
[[ -z $(lsblk -nro MOUNTPOINT "$DEV" | tr -d '[:space:]') ]] || { echo "partitions of $DEV are mounted — unmount them first"; exit 1; }
trap 'mountpoint -q $M && umount $M; true' EXIT
P1=${DEV}1; P2=${DEV}2
[[ $DEV == *[0-9] ]] && { P1=${DEV}p1; P2=${DEV}p2; }
[[ $(blkid -o value -s LABEL $P2) == SWR-GEN && $(blkid -o value -s LABEL $P1) == "SWITCH SD" ]] || { echo "not a Switch SD card with gentoo-switch-deck"; exit 1; }
( cd "$(dirname "$IMAGE")" && sha256sum -c --quiet "$(basename "$IMAGE").sha256" ) || { echo "image checksum mismatch"; exit 1; }

echo "== 1/3 unpacking the image on the PC ($ST)"
rm -rf "$ST"; mkdir -p "$ST"
zstd -dc "$IMAGE" | tar -xpf - --numeric-owner --xattrs --xattrs-include='*' -C "$ST"

echo "== 2/3 writing only the changes to the SD card"
mkdir -p $M; mount $P2 $M
rsync -aHAX --numeric-ids --delete --info=stats1 \
	--exclude=/home/ --exclude=/root/ --exclude=/lost+found/ \
	--exclude=/etc/shadow --exclude=/etc/shadow- --exclude='/etc/ssh/ssh_host_*' --exclude=/etc/.resized --exclude=/etc/machine-id \
	--exclude=/etc/passwd --exclude=/etc/passwd- --exclude=/etc/group --exclude=/etc/group- --exclude=/etc/gshadow --exclude=/etc/gshadow- \
	--exclude=/etc/doas.conf --exclude=/etc/subuid --exclude=/etc/subgid \
	--exclude=/etc/NetworkManager/system-connections/ \
	--exclude=/var/log/ --exclude=/var/lib/NetworkManager/ --exclude=/var/lib/bluetooth/ \
	--exclude=/var/lib/chrony/ --exclude=/var/lib/nvpmodel/ --exclude=/var/lib/dbus/ --exclude=/var/lib/sddm/ \
	--exclude=/var/lib/seedrng/ --exclude=/var/lib/flatpak/ --exclude=/var/lib/misc/ \
	"$ST/" $M/
umount $M

echo "== 3/3 hekate boot files"
mount $P1 $M
cp "$ST"/opt/switchroot/bootstack/{bl31.bin,bl33.bin,boot.scr,initramfs,nx-plat.dtimg,uImage} $M/switchroot/gentoo/
cp "$REPO"/boot/bootlogo.bmp "$REPO"/boot/icon.bmp $M/switchroot/gentoo/
# text boot instead of the switchroot splash, console on the internal panel rotated to landscape
cp $M/switchroot/gentoo/initramfs $M/switchroot/gentoo/initramfs.switchroot
python3 -I "$REPO/boot/make-text-initramfs.py" $M/switchroot/gentoo/initramfs.switchroot "$REPO/boot/ply-image-text" $M/switchroot/gentoo/initramfs
sed -i '/^fbconsole=/d; /^bootargs_extra=/d' $M/bootloader/ini/L4T-gentoo.ini
printf 'fbconsole=0\nbootargs_extra=fbcon=rotate:3\n' >> $M/bootloader/ini/L4T-gentoo.ini
umount $M; sync; rmdir $M
rm -rf "$ST"
echo "DONE: eject ${DEV}, then in hekate Launch -> \"L4T Gentoo\""
