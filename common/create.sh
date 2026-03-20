#!/bin/sh
#
# Copyright (C) 2017 Preflex
# Copyright (C) 2017-2021 elros34
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program.  If not, see <http://www.gnu.org/licenses/>

set -e
. ./common.sh

ubuchroot_createsh_img_and_extract() {
    print_info "Due to bug in pkcon which is used in scripts, all your outdated and unrelated packages will be upgraded :O"

    if [ "$(df -TP . | awk '/dev/{print $2}')" = "vfat" ]; then
        print_info "Using fat partition for bash scripts is probably bad idea"
        sleep 3
    fi
    
    if [ "$(whoami)" != "root" ]; then
        print_info "run me as root!"
        exit 1
    fi
 
    [ -z "$(which rsync)" ] && ubuchroot_pkcon install -y rsync
    [ -z "$(which sudo)" ] && ubuchroot_pkcon install -y sudo
    
    # Never mount /dev twice
    if [ $(mount | grep $CHROOT_DIR | wc -l) -gt 5 ]; then
        print_info "$CHROOT_DIR already mounted"
        ./close.sh
        exit 1
    fi
    
    if echo "$CHROOT_SRC" | grep -q '\.'; then
        print_info "Using ext4 image $CHROOT_SRC for rootfs. Is that correct? [Y/n]"
        read yn
        case "$yn" in [nN]*) exit 1 ;; esac
        
        CHROOT_IMG=$CHROOT_SRC
        FREE_SPACE="$(df -h $(dirname $CHROOT_IMG) | tail -n1 | awk '{print $4}')"
        print_info "$FREE_SPACE space available ($IMG_SIZE needed), continue? [Y/n]"
        read yn
        case "$yn" in
            [nN]*)
                ./close.sh
                exit 1
                ;;
        esac

        if [ -f $CHROOT_IMG ]; then
            print_info "$CHROOT_IMG exists, do you want to overwrite it? [y/N]"
            read yn
            case "$yn" in
                [yY]*)
                    ubuchroot_cleanup
                    /bin/rm -f $CHROOT_IMG
                    ;;
                *)
                    ./close.sh
                    exit 1
                    ;;
            esac
        fi

        print_info "Creating image..."
        dd if=/dev/zero bs=1 count=0 seek=$IMG_SIZE of=$CHROOT_IMG
        chown $HOST_USER:$HOST_USER $CHROOT_IMG || true
        mkfs.ext4 -O ^has_journal,^metadata_csum,^64bit $CHROOT_IMG
        e2fsck -yf $CHROOT_IMG
    else
        # TODO check whether directory is empty
        print_info "Using directory: \"$CHROOT_SRC/\" for rootfs. Is that correct? [Y/n]"
        read yn
        case "$yn" in [nN]*) exit 1 ;; esac
        separate_filesystem=0
        mkdir -p $CHROOT_SRC
    fi

    mkdir -p $CHROOT_DIR
    touch .copied
    ubuchroot_add_to_copied "$CHROOT_DIR"
    chown $HOST_USER:$HOST_USER .copied
    
    ubuchroot_mount_img
    touch $CHROOT_DIR/.nomedia
    touch $CHROOT_DIR/.chroot
    ln -fs $CHROOT_DIR $DISTRO
    chown --no-dereference $HOST_USER:$HOST_USER $DISTRO

    TARBALL=$(basename $TARGET_URL)
    if [ ! -e $TARBALL ] || [ $(du -m $TARBALL | cut -f1) -lt 20 ]; then
        rm -f $TARBALL
        curl -O -J -L $TARGET_URL
        chown $HOST_USER:$HOST_USER $TARBALL
    fi
    
    if [ $(du -m $TARBALL | cut -f1) -lt 20 ]; then
        print_info "Can't download tarball"
        exit 1
    fi

    print_info "Extracting..."
    case "$TARBALL" in
        *"tar.gz")
            tar --numeric-owner -pxzf $TARBALL -C $CHROOT_DIR/
            ;;
        *"tar.7z")
            ubuchroot_pkcon install -y p7zip-full
            7z x -so $TARBALL | tar --numeric-owner -pxf - -C $CHROOT_DIR/
            ;;
    esac

}

ubuchroot_createsh_prepare_dirs() {
    mkdir -p $CHROOT_DIR/usr/share/ubuchroot/
    mkdir -p $CHROOT_DIR/home/host-user
    chown $HOST_USER:$HOST_USER $CHROOT_DIR/home/host-user
    mkdir -p $CHROOT_DIR/home/$USER_NAME
    mkdir -p $CHROOT_DIR/run/display
    mkdir -p $CHROOT_DIR/media/sdcard
    mkdir -p $CHROOT_DIR/run/dbus # /var/run -> /run
    mkdir -p $CHROOT_DIR/var/lib/dbus
    mkdir -p $CHROOT_DIR/parentroot
}

ubuchroot_createsh_prepare_ssh() {
    mkdir -p $CHROOT_DIR/home/$USER_NAME/.ssh/
    touch $CHROOT_DIR/home/$USER_NAME/.ssh/authorized_keys
    chmod 0600 $CHROOT_DIR/home/$USER_NAME/.ssh/authorized_keys
    ubuchroot_host_user_exe "ssh-keygen -R [localhost]:$SSH_PORT" || true
}

ubuchroot_createsh_chroot() {
    ubuchroot_mount
    ubuchroot_prepare_and_chroot /usr/share/ubuchroot/create.sh
    # test connection and update known_hosts
    ubuchroot_chroot /usr/share/ubuchroot/chroot.sh true
    ubuchroot_host_user_exe "ssh -p $SSH_PORT -o StrictHostKeyChecking=no $USER_NAME@localhost true" || true
    ubuchroot_cleanup
}

ubuchroot_createsh_install_desktops() {
    if [ "$ON_DEVICE" = "1" ]; then
        ubuchroot_install_desktop "$DISTRO_PREFIX-shell.desktop"
        ubuchroot_install_desktop "$DISTRO_PREFIX-close.desktop"
        ubuchroot_install_desktop "$DISTRO_PREFIX-agent.desktop"
    fi
}

ubuchroot_createsh() {
    ubuchroot_createsh_img_and_extract
    ubuchroot_createsh_prepare_dirs
    ubuchroot_createsh_prepare_ssh
    ubuchroot_createsh_chroot
    ubuchroot_createsh_install_desktops
}

ubuchroot_createsh_install_helper() {
    shPath=/usr/local/bin/"$DISTRO_PREFIX"chroot.sh
    [ ! -f "$DISTRO_PREFIX"chroot.sh ] && return 0
    sed "s|UBCHROOT_PATH|$PWD|g" "$DISTRO_PREFIX"chroot.sh > $shPath
    ubuchroot_add_to_copied $shPath
    chmod a+x $shPath
}




