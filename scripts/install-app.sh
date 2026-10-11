#!/bin/bash
set -euo pipefail

APP_INPUT="${1:?usage: ./install-app.sh <static-x86_64-executable>}"
APP="$(readlink -f -- "$APP_INPUT")"
if [[ ! -f "$APP" || ! -x "$APP" ]]; then
    echo "$APP_INPUT is not an executable file" >&2
    exit 1
fi

cd "$(dirname "$0")"

if ! file "$APP" | grep -q 'x86-64'; then
    echo "$APP is not an x86-64 executable" >&2
    exit 1
fi

if ! file "$APP" | grep -q 'statically linked'; then
    echo "$APP is not statically linked; rebuild it with -static" >&2
    exit 1
fi

DISK_IMG="../vm/disk/rootfs.img"
if [[ ! -f "$DISK_IMG" ]]; then
    echo "Disk image $DISK_IMG not found" >&2
    exit 1
fi

debugfs -w "$DISK_IMG" -R "mkdir /student" 2>/dev/null || true
debugfs -w "$DISK_IMG" -R "rm /student/app" 2>/dev/null || true
debugfs -w "$DISK_IMG" -R "write $APP /student/app"
debugfs -w "$DISK_IMG" -R "set_inode_field /student/app i_mode 0100755"

debugfs -w "$DISK_IMG" -R "rm /ptp.ko" 2>/dev/null || true
debugfs -w "$DISK_IMG" -R "write ../vm/kernel/modules/ptp.ko /ptp.ko"
debugfs -w "$DISK_IMG" -R "rm /gps.ko" 2>/dev/null || true
debugfs -w "$DISK_IMG" -R "write ../vm/kernel/modules/gps.ko /gps.ko"

echo "Installed $APP as /student/app in $DISK_IMG. It will execute during /init."
