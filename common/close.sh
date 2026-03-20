#!/bin/sh
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
UBCHROOT_DIR="$(dirname "$SCRIPT_DIR")/ubuntu"
cd "$UBCHROOT_DIR"
. ./variables.sh
. ./common.sh
eval $TRACE_CMD

CHROOT_DIR=${1:-"$CHROOT_DIR"}

if ! mountpoint -q $CHROOT_DIR; then
    print_info "$CHROOT_DIR not mounted"
    rm -f .closing
    exit 0
fi

if [ "$(whoami)" != "root" ]; then
    print_info "run me as root!"
    exit 10
fi

ubuchroot_cleanup force

