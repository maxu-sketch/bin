#!/bin/bash

# -----------------
# imgファイルの指定
IMAGE_PATH="$HOME/kernel-image/ubuntu-24.04.4-preinstalled-server-riscv64_ima.img"

# qemu-system-riscv64の入ってるディレクトリを指定
BUILD_DIR_PATH="$HOME/qemu-build"

# -----------------

MOUNT_POINT="/mnt2"

# 後始末用
cleanup() {
    echo -e "\n[Cleanup] Cleaning up before exit..."
    if mountpoint -q "$MOUNT_POINT"; then
        sudo umount "$MOUNT_POINT" && echo "Unmounted $MOUNT_POINT"
    fi
    if [ -n "$LOOP_DEV" ]; then
        sudo losetup -d "$LOOP_DEV" && echo "Detached $LOOP_DEV"
    fi
    echo "[Cleanup] Done. Safe to exit."
}

# トラップの設定
# スクリプトが終了(EXIT)したり、中断(INT/TERM)された時にcleanup関数を実行する
trap cleanup EXIT INT TERM

# メイン処理
echo "Assigning loop device..."
LOOP_DEV=$(sudo losetup -Pf --show "$IMAGE_PATH")
echo "Using: $LOOP_DEV"

sudo mount "${LOOP_DEV}p1" "$MOUNT_POINT"
mkdir -p /tmp/emulated_tpm

echo "--------------------------------------------------"
echo " Mounted to $MOUNT_POINT. "
echo " You can work now. Press [Enter] to finish and cleanup."
echo "--------------------------------------------------"

# ソケット設定，実行
swtpm socket --tpmstate dir=/tmp/emulated_tpm \
         --ctrl type=unixio,path=/tmp/emulated_tpm/swtpm-sock \
         --log level=20 --tpm2 \
         --daemon

$BUILD_DIR_PATH/qemu-system-riscv64 \
  -machine virt -cpu rv64 -m 4G -smp 2 \
  -nographic \
  -kernel /usr/lib/u-boot/qemu-riscv64_smode/uboot.elf \
  -netdev user,id=net0,hostfwd=tcp::2222-:22 \
  -device virtio-net-device,netdev=net0 \
  -device virtio-rng-pci \
  -drive file="$IMAGE_PATH",format=raw,if=virtio\
  -chardev socket,id=chrtpm,path=/tmp/emulated_tpm/swtpm-sock \
  -tpmdev emulator,id=tpm0,chardev=chrtpm \
  -device tpm-tis-device,tpmdev=tpm0
