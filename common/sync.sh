#!/bin/sh
set -e
. ./variables.sh
. ./common.sh
# only for install helper function
. ../common/create.sh
eval $TRACE_CMD


if [ "$(whoami)" != "root" ]; then
    print_info "run me as root!"
    exit 1
fi

if [ $# -gt 0 ]; then
    if [ "$1" = "--all" ] || [ "$1" = "-a" ]; then
        /bin/rm -f .xkeyboard_synced
        /bin/rm -f .screen_dimensions_set
        ubuchroot_host_user_exe "ssh-keygen -R [localhost]:$SSH_PORT" || true
        ubuchroot_createsh_install_helper
    else
        print_msg "Usage: $0 [OPTION]"
        print_msg "Options: \n  --all, -a   sync also xkeyboard, screen dimensions, known_hosts and helper script"
        exit 1
    fi
fi


MOUNTS=$(mount | grep $CHROOT_DIR | wc -l)
if [ $MOUNTS -gt 5 ]; then
    ubuchroot_prepare_and_chroot /usr/share/ubuchroot/chroot.sh true
else
    if [ $MOUNTS -gt 0 ]; then
        print_info "$CHROOT_DIR partially mounted"
        ./close.sh
    fi
    ubuchroot_mount_img
    ubuchroot_mount
    ubuchroot_prepare_and_chroot /usr/share/ubuchroot/chroot.sh true
fi

print_info "Synchronization completed"

