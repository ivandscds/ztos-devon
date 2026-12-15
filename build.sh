#!/bin/sh
# Kernel sm6225-mainline + device tree minimo para Moto G32 (devon).
# Shim, pack-shim.py, mkbootimg.py y la config base: Sype0/pmos-tapas (GPL-2.0).
set -eu
REF_COMMIT=c5b6ab106f8277908a56b77a6a595d4ad0531dba
KERNEL_COMMIT=b8463e4b9111517f89da970d1e1145b851ce8d48
KERNEL_URL=https://gitlab.postmarketos.org/sm6225-mainline/kernels/linux-v.7.2.1/-/archive/$KERNEL_COMMIT.tar.gz

ROOT=$(cd "$(dirname "$0")" && pwd)
WORK=$ROOT/work
OUT=$ROOT/out
REF=$WORK/ref
SRC=$WORK/linux
KOUT=$WORK/kout
DTS=arch/arm64/boot/dts/qcom
KMAKE="make -C $SRC O=$KOUT ARCH=arm64 LLVM=1"
mkdir -p "$WORK" "$OUT" "$SRC" "$KOUT" "$WORK/empty"

[ -d "$REF" ] || git clone -q https://github.com/Sype0/pmos-tapas "$REF"
git -C "$REF" checkout -q "$REF_COMMIT"
curl -fL --retry 3 "$KERNEL_URL" | tar -xz --strip-components=1 -C "$SRC"

cp "$ROOT/sm6225-motorola-devon.dts" "$SRC/$DTS/"
echo 'dtb-$(CONFIG_ARCH_QCOM) += sm6225-motorola-devon.dtb' >>"$SRC/$DTS/Makefile"

BB=$(command -v busybox)
file -L "$BB" | grep -Eq 'ARM aarch64.*static' || { echo "busybox no es aarch64 estatico"; exit 1; }
cat >"$WORK/initramfs.list" <<LIST
dir /bin 755 0 0
file /bin/busybox $(readlink -f "$BB") 755 0 0
file /init $ROOT/init 755 0 0
dir /dev 755 0 0
nod /dev/console 600 0 0 c 5 1
LIST

cp "$REF/config/base.config" "$KOUT/.config"
cat >"$WORK/devon.config" <<CFG
CONFIG_LOCALVERSION="-devon"
CONFIG_CMDLINE="console=tty0 consoleblank=0 loglevel=7 printk.devkmsg=on clk_ignore_unused pd_ignore_unused fw_devlink=off"
CONFIG_CMDLINE_FROM_BOOTLOADER=y
CONFIG_DEBUG_INFO_NONE=y
CONFIG_USB_CONFIGFS_RNDIS=y
CONFIG_SPI_SPIDEV=y
CONFIG_INPUT_UINPUT=y
CONFIG_INITRAMFS_SOURCE="$WORK/initramfs.list"
CFG
"$SRC/scripts/kconfig/merge_config.sh" -m -O "$KOUT" "$KOUT/.config" "$WORK/devon.config"
$KMAKE olddefconfig
grep -q "^CONFIG_USB_CONFIGFS_RNDIS=y" "$KOUT/.config" || { echo "RNDIS no quedo activado"; exit 1; }
grep -q "^CONFIG_SPI_SPIDEV=y" "$KOUT/.config" || { echo "SPIDEV no quedo activado"; exit 1; }
grep -q "^CONFIG_INPUT_UINPUT=y" "$KOUT/.config" || { echo "UINPUT no quedo activado"; exit 1; }
$KMAKE -j"$(nproc)" Image qcom/sm6225-motorola-devon.dtb

clang --target=aarch64-linux-gnu -c "$REF/shim/start.S" -o "$WORK/shim.o"
ld.lld -T "$REF/shim/shim.ld" --build-id=none -o "$WORK/shim.elf" "$WORK/shim.o"
llvm-objcopy -O binary "$WORK/shim.elf" "$WORK/shim.bin"

python3 "$REF/scripts/pack-shim.py" "$WORK/shim.bin" "$KOUT/$DTS/sm6225-motorola-devon.dtb" \
	"$KOUT/arch/arm64/boot/Image" "$WORK/kernel.bin"
(cd "$WORK/empty" && find . | cpio -o -H newc --quiet | gzip -9n) >"$WORK/empty.cpio.gz"
python3 "$REF/scripts/mkbootimg.py" --header_version 3 \
	--kernel "$WORK/kernel.bin" --ramdisk "$WORK/empty.cpio.gz" \
	--os_version 17.0.0 --os_patch_level 2026-10 --cmdline "" \
	--output "$OUT/boot-devon.img"
cp "$KOUT/$DTS/sm6225-motorola-devon.dtb" "$KOUT/.config" "$OUT/"
ls -l "$OUT"
sudo sh "$ROOT/rootfs.sh"
