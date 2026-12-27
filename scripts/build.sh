#!/usr/bin/env bash
# Rebuild the FRITZ!Box 7510 OpenWrt images from the pinned OpenWrt commit.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OPENWRT_COMMIT="1e7005674ee9c266bdf60dc05e3ecbd083845e27"
WORKDIR="${OPENWRT_DIR:-$ROOT/build/openwrt}"
JOBS="${JOBS:-$(nproc)}"

if [ ! -d "$WORKDIR/.git" ]; then
	mkdir -p "$(dirname "$WORKDIR")"
	git clone https://github.com/openwrt/openwrt.git "$WORKDIR"
fi

git -C "$WORKDIR" fetch --depth 1 origin "$OPENWRT_COMMIT"
git -C "$WORKDIR" checkout --force "$OPENWRT_COMMIT"
git -C "$WORKDIR" clean -fd
git -C "$WORKDIR" apply "$ROOT/patches/0001-fritzbox-7510.patch"

cd "$WORKDIR"
./scripts/feeds update -a
./scripts/feeds install -a

cat > .config << 'EOF'
CONFIG_TARGET_qualcommax=y
CONFIG_TARGET_qualcommax_ipq50xx=y
CONFIG_TARGET_qualcommax_ipq50xx_DEVICE_avm_fritzbox-7510=y
CONFIG_TARGET_ROOTFS_INITRAMFS=y
CONFIG_TARGET_ROOTFS_SQUASHFS=y
CONFIG_PACKAGE_luci=y
EOF
make defconfig

# Ubuntu points /usr/bin/cc at clang, while libstdc++ development files
# belong to gcc. Host tools such as elfutils then fail to link.
make -j"$JOBS" tools/compile
if staging_gcc="$WORKDIR/staging_dir/host/bin/gcc"; [ -x "$staging_gcc" ]; then
	if "$staging_gcc" --version 2>/dev/null | grep -qi clang; then
		ln -sfn "$(command -v gcc)" "$WORKDIR/staging_dir/host/bin/gcc"
		ln -sfn "$(command -v g++)" "$WORKDIR/staging_dir/host/bin/g++"
		ln -sfn "$(command -v gcc)" "$WORKDIR/staging_dir/host/bin/cc"
		ln -sfn "$(command -v g++)" "$WORKDIR/staging_dir/host/bin/c++"
	fi
fi

make -j"$JOBS"

OUT="$WORKDIR/bin/targets/qualcommax/ipq50xx"
mkdir -p "$ROOT/firmware"
cp "$OUT"/openwrt-qualcommax-ipq50xx-avm_fritzbox-7510-initramfs-uImage.itb "$ROOT/firmware/"
cp "$OUT"/openwrt-qualcommax-ipq50xx-avm_fritzbox-7510-squashfs-sysupgrade.bin "$ROOT/firmware/"
( cd "$ROOT/firmware" && sha256sum openwrt-qualcommax-ipq50xx-avm_fritzbox-7510-* > SHA256SUMS )
echo "Images written to $ROOT/firmware"
