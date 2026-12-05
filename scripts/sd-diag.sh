#!/bin/bash
# Diagnostics for a Switch SD card with gentoo-switch-deck (root, SD in USB mass storage mode):
# copies the logs of the last boot to $WORK_DIR/logs/<time> and can switch the boot mode.
#   scripts/sd-diag.sh /dev/sdX [text|gui]
#   text = no graphical autostart (SDDM), verbose OpenRC — to see which service fails; gui = back to normal
set -euo pipefail
REPO=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
# shellcheck source=/dev/null
. "$REPO/config.sh"
DEV=${1:?usage: $0 /dev/sdX [text|gui]}; MODE=${2:-}; M=/mnt/switch-diag
OUT=$WORK_DIR/logs/$(date +%Y%m%d-%H%M)
[[ $(id -u) == 0 ]] || { echo "run as root"; exit 1; }
[[ -b $DEV ]] || { echo "not a block device: $DEV"; exit 1; }
[[ -z $(lsblk -nro MOUNTPOINT "$DEV" | tr -d '[:space:]') ]] || { echo "partitions of $DEV are mounted — unmount them first"; exit 1; }
trap 'mountpoint -q $M && umount $M; true' EXIT
P1=${DEV}1; P2=${DEV}2
[[ $DEV == *[0-9] ]] && { P1=${DEV}p1; P2=${DEV}p2; }
[[ $(blkid -o value -s LABEL $P2) == SWR-GEN && $(blkid -o value -s LABEL $P1) == "SWITCH SD" ]] || { echo "not a Switch SD card with gentoo-switch-deck"; exit 1; }
mkdir -p $M "$OUT"
mount -o ro $P2 $M
for f in var/log/switch-diag.txt var/log/rc.log var/log/dmesg var/log/Xorg.0.log var/log/Xorg.0.log.old var/log/sddm.log \
         var/log/nv-init.log var/log/nvpmodel.log home/$SWITCH_USER/.local/share/sddm/xorg-session.log etc/inittab; do
	[[ -e $M/$f ]] && cp "$M/$f" "$OUT/$(echo "$f" | tr / _)" || true
done
ls -la $M/var/log > "$OUT/varlog-ls.txt"
umount $M
if [[ $MODE == text || $MODE == gui ]]; then
	mount $P2 $M
	if [[ $MODE == text ]]; then
		rm -f $M/etc/runlevels/default/display-manager
		sed -i 's|^#*rc_verbose=.*|rc_verbose="YES"|' $M/etc/rc.conf
	else
		ln -sf /etc/init.d/display-manager $M/etc/runlevels/default/display-manager
		sed -i 's|^rc_verbose=.*|#rc_verbose=no|' $M/etc/rc.conf
	fi
	umount $M
fi
mount -o ro $P1 $M
cp $M/bootloader/ini/L4T-gentoo.ini "$OUT/" 2>/dev/null || true
umount $M; sync; rmdir $M
echo "Logs: $OUT"; ls "$OUT"
echo "DONE: eject ${DEV}"
