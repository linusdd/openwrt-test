#!/usr/bin/env bash
# Pack the FRITZ!Box 7510 RAM image that EVA loads directly.
# The full LuCI root filesystem pushes the kernel FIT over the 8 MiB
# inner-FIT limit, so this image carries only the install system.
set -euo pipefail

OW="${1:?OpenWrt directory}"
OUT="${2:?output image}"
JOBS="${JOBS:-$(nproc)}"
LIMIT=$((8 * 1024 * 1024))

ROOTFS="$(echo "$OW"/build_dir/target-*/root-qualcommax)"
KDIR="$(echo "$OW"/build_dir/target-*/linux-qualcommax_ipq50xx)"
if [ ! -d "$ROOTFS" ] || [ ! -d "$KDIR" ]; then
	echo "OpenWrt build directories are missing under $OW" >&2
	exit 1
fi

SLIM="$(mktemp -d)"
BACKUP="$(mktemp -d)"
restore_root() {
	if [ -d "$BACKUP/root" ]; then
		rm -rf "$ROOTFS"
		mv "$BACKUP/root" "$ROOTFS"
	fi
	if [ -f "$BACKUP/images/root.squashfs" ]; then
		cp -a "$BACKUP/images/root.squashfs" "$KDIR/root.squashfs"
	fi
	if [ -f "$BACKUP/images/openwrt-qualcommax-ipq50xx-avm_fritzbox-7510-squashfs-sysupgrade.bin" ]; then
		cp -a "$BACKUP/images/openwrt-qualcommax-ipq50xx-avm_fritzbox-7510-squashfs-sysupgrade.bin" \
			"$OW/bin/targets/qualcommax/ipq50xx/"
	fi
	rm -rf "$SLIM" "$BACKUP"
}
trap restore_root EXIT

cp -a "$ROOTFS"/. "$SLIM"/
# LAN, SSH and NAND tools are enough to write the sysupgrade image.
rm -rf \
	"$SLIM/www" \
	"$SLIM/lib/firmware/ath11k" \
	"$SLIM/lib/apk" \
	"$SLIM/usr/lib/lua" \
	"$SLIM/usr/lib/ucode/luci" \
	"$SLIM/usr/share/luci" \
	"$SLIM/usr/share/hostap" \
	"$SLIM/usr/share/rpcd"
rm -f \
	"$SLIM"/lib/modules/*/ath11k.ko \
	"$SLIM"/lib/modules/*/ath11k_ahb.ko \
	"$SLIM"/lib/modules/*/cfg80211.ko \
	"$SLIM"/lib/modules/*/mac80211.ko \
	"$SLIM"/lib/modules/*/ext4.ko \
	"$SLIM"/lib/modules/*/jbd2.ko \
	"$SLIM"/lib/modules/*/mbcache.ko \
	"$SLIM"/lib/modules/*/crc32c-cryptoapi.ko \
	"$SLIM"/lib/modules/*/dwc3.ko \
	"$SLIM"/lib/modules/*/dwc3-qcom.ko \
	"$SLIM"/lib/modules/*/dwc3-qcom-legacy.ko \
	"$SLIM"/lib/modules/*/xhci-hcd.ko \
	"$SLIM"/lib/modules/*/xhci-pci.ko \
	"$SLIM"/lib/modules/*/xhci-plat-hcd.ko \
	"$SLIM"/lib/modules/*/roles.ko \
	"$SLIM"/lib/modules/*/ppp_async.ko \
	"$SLIM"/lib/modules/*/ppp_generic.ko \
	"$SLIM"/lib/modules/*/pppoe.ko \
	"$SLIM"/lib/modules/*/pppox.ko \
	"$SLIM"/lib/modules/*/slhc.ko \
	"$SLIM"/lib/modules/*/qrtr.ko \
	"$SLIM"/lib/modules/*/qrtr-smd.ko \
	"$SLIM"/lib/modules/*/qmi_helpers.ko \
	"$SLIM"/usr/sbin/wpad \
	"$SLIM"/usr/sbin/hostapd \
	"$SLIM"/usr/sbin/wpa_supplicant \
	"$SLIM"/usr/sbin/uhttpd \
	"$SLIM"/usr/sbin/iw \
	"$SLIM"/usr/sbin/mke2fs \
	"$SLIM"/usr/sbin/e2fsck \
	"$SLIM"/usr/sbin/losetup \
	"$SLIM"/usr/sbin/pppd \
	"$SLIM"/usr/sbin/odhcp6c \
	"$SLIM"/usr/sbin/odhcpd \
	"$SLIM"/usr/lib/libiwinfo.so* \
	"$SLIM"/usr/lib/libext2fs.so* \
	"$SLIM"/usr/lib/libblkid.so* \
	"$SLIM"/sbin/wifi

# The image install rebuilds the root filesystem too. Keep the full
# sysupgrade artifacts and put them back after the slim kernel is built.
BIN="$OW/bin/targets/qualcommax/ipq50xx"
SYSUPGRADE="openwrt-qualcommax-ipq50xx-avm_fritzbox-7510-squashfs-sysupgrade.bin"
mkdir -p "$BACKUP/images"
cp -a "$KDIR/root.squashfs" "$BACKUP/images/" 2>/dev/null || true
cp -a "$BIN/$SYSUPGRADE" "$BACKUP/images/" 2>/dev/null || true

mv "$ROOTFS" "$BACKUP/root"
cp -a "$SLIM" "$ROOTFS"
LINUX_DIR="$(echo "$KDIR"/linux-6.18.*)"
rm -f "$LINUX_DIR/.image" "$KDIR/.image_install" "$KDIR/Image-initramfs" "$KDIR/vmlinux-initramfs" "$KDIR/vmlinux-initramfs.elf"
make -C "$OW" target/linux/install -j"$JOBS"

if [ -f "$BACKUP/images/root.squashfs" ]; then
	cp -a "$BACKUP/images/root.squashfs" "$KDIR/root.squashfs"
fi
if [ -f "$BACKUP/images/$SYSUPGRADE" ]; then
	cp -a "$BACKUP/images/$SYSUPGRADE" "$BIN/$SYSUPGRADE"
fi

WORK="$(mktemp -d)"
export PATH="$OW/staging_dir/host/bin:$PATH"
export STAGING_DIR_HOST="$OW/staging_dir/host"
"$STAGING_DIR_HOST/bin/lzma" e "$KDIR/Image-initramfs" -lc1 -lp2 -pb2 "$WORK/kernel.lzma"
bash "$OW/scripts/fit-avm-7510.sh" "$WORK/initramfs.itb" "$WORK/kernel.lzma" \
	"$KDIR/image-ipq5018-fritzbox-7510.dtb" \
	"$KDIR/image-ipq5018-fritzbox-7510-hw2.dtb" \
	0x41000000 0x43000000
"$OW/scripts/fit-add-avm-header.sh" "$WORK/initramfs.itb" > "$WORK/initramfs-avm.itb"

size="$(stat -c%s "$WORK/initramfs-avm.itb")"
kernel_size="$(stat -c%s "$KDIR/Image-initramfs")"
if [ "$size" -gt "$LIMIT" ]; then
	echo "RAM image is $size bytes, above the 7510 limit of $LIMIT bytes." >&2
	exit 1
fi
if [ "$kernel_size" -ge $((0x43000000 - 0x41000000)) ]; then
	echo "Uncompressed initramfs kernel does not fit below the device tree." >&2
	exit 1
fi

mkdir -p "$(dirname "$OUT")"
cp "$WORK/initramfs-avm.itb" "$OUT"
rm -rf "$WORK"
echo "RAM image $OUT ($size bytes)"
