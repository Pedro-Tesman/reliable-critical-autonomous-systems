#!/bin/bash
set -euo pipefail

IMG=vm/disk/rootfs.img
QCOW=rootfs.qcow2
BUSYBOX=vm/disk/rootfs

dd if=/dev/zero of="$IMG" bs=1M count=90 status=progress
mkfs.ext4 -F "$IMG"
CMDS=$(mktemp)
trap 'rm -f "$CMDS"' EXIT

{
    (cd "$BUSYBOX" && find . -mindepth 1 -type d | sed 's|^\./||')
    printf '%s\n' dev proc sys etc
} | sort -u | while read -r d; do
    echo "mkdir /$d" >> "$CMDS"
done

(cd "$BUSYBOX" && find . -mindepth 1 -type f | sed 's|^\./||') | while read -r f; do
    echo "write \"$BUSYBOX/$f\" \"/$f\"" >> "$CMDS"
    mode=$(stat -c '%a' "$BUSYBOX/$f")
    printf 'sif "/%s" mode 0100%s\n' "$f" "$mode" >> "$CMDS"
done

(cd "$BUSYBOX" && find . -mindepth 1 -type l | sed 's|^\./||') | while read -r l; do
    tgt=$(readlink "$BUSYBOX/$l")
    echo "symlink \"/$l\" \"$tgt\"" >> "$CMDS"
done

echo "write vm/disk/init /init" >> "$CMDS"
echo "set_inode_field /init mode 0100755" >> "$CMDS"

debugfs -w -f "$CMDS" "$IMG"

# qemu-img convert -f raw -O qcow2 "$IMG" "$QCOW"

echo "OK: $QCOW gerado"
