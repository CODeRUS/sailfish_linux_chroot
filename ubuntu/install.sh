#!/bin/sh
set -e
cd $(dirname $(readlink -f $0))
. ./common.sh
eval $TRACE_CMD

if [ "$(whoami)" != "root" ]; then
    print_info "run me as root!"
    exit 1
fi

if [ $# -eq 0 ]; then
    print_msg "Usage: $0 (kwin | lxde | xfce4 | weston | qxcompositor | libhybris | chromium-browser | qtwayland)"
    exit 1
fi


copy_configs() {
    for opt in $@; do
        case $opt in
        "kwin")
            cp -f configs/kwinrc $CHROOT_DIR/home/$USER_NAME/.config/
            ubuchrootrc_sed "s|display/wayland-$DISTRO_PREFIX-1|display/wayland-0|"
            ;;
        "xfce4")
            ubuchroot_install_desktop "$DISTRO_PREFIX-xfce.desktop"
            ;;
        "weston")
            cp -f configs/weston.ini $CHROOT_DIR/home/$USER_NAME/.config/
            ubuchrootrc_sed "s|display/wayland-$DISTRO_PREFIX-1|display/wayland-0|"
            ;;
        "qxcompositor")
            if [ "$ON_DEVICE" = "1" ]; then
                if [ -z "$(which qxcompositor)" ] ; then
                    ubuchroot_pkcon install -y qxcompositor
                    if [ -z "$(which qxcompositor)" ] ; then
                        ubuchroot_add_repo_and_install qxcompositor "http://repo.merproject.org/obs/home:/elros34:/sailfishapps"
                    fi
                fi
            fi
            mkdir -p $CHROOT_DIR/usr/local/bin/
            install -m 755 -o root xwayland/Xwayland $CHROOT_DIR/usr/local/bin/
            ubuchrootrc_sed "s|display/wayland-0|display/wayland-$DISTRO_PREFIX-1|"
            mkdir -p $CHROOT_DIR/home/$USER_NAME/.config/autostart/
            /bin/cp -f configs/xhost.desktop $CHROOT_DIR/home/$USER_NAME/.config/autostart/
            ;;
        "chromium-browser")
            ubuchroot_install_desktop "$DISTRO_PREFIX-chromium-browser.desktop"
            ;;
        "libhybris"|"qtwayland"|"lxde")
            echo $opt
            ;;
        *)
            print_info "Wrong arg $opt"
            ;;
        esac
    done
}

MOUNTS=$(mount | grep $CHROOT_DIR | wc -l)
if [ $MOUNTS -gt 5 ]; then
    copy_configs $@
    echo "$CHROOT_DIR already mounted"
    echo "chrooting"
    ubuchroot_chroot /usr/share/ubuchroot/install.sh $@
    ubuchroot_cleanup
    exit
elif [ $MOUNTS -gt 0 ]; then
    echo "$CHROOT_DIR partially mounted"
    ./close.sh
    exit 1
fi

ubuchroot_mount_img
ubuchroot_mount
copy_configs $@
ubuchroot_prepare_and_chroot /usr/share/ubuchroot/install.sh $@
ubuchroot_cleanup


