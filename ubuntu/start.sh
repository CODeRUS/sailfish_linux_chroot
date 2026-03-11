#!/bin/sh
set -e
cd $(dirname $(readlink -f $0))
. ./common.sh
eval $TRACE_CMD

[ -f .closing ] && print_info "still closing!" && exit 1

if [ $# -eq 0 ]; then
    print_msg "Usage: $0 (xfce4 | chromium | qxcompositor | xwayland [application])"
    exit 1
fi

run_qxcompositor() {
    case "$1" in
        qxcompositor|xfce4|chromium|chromium-browser|xwayland)
        if [ "$ON_DEVICE" = "1" ]; then
            # TODO: multi instances
            if [ -n "$(ubuchroot_qxcompositor_pid)" ]; then
                print_info "qxcompositor already running"
                ubuchroot_host_user_exe "invoker -s --type=silica-qt5 qxcompositor"
                return 0
            fi

            [ "$QXCOMPOSITOR_PORTRAIT" = "1" ] && args="-o portrait"
            ubuchroot_host_user_exe "invoker -s --type=silica-qt5 qxcompositor --wayland-socket-name ../../display/wayland-$DISTRO_PREFIX-1 -u $USER_NAME -p $SSH_PORT $args" &

            for i in 1 2 3 4 5 6 7 8 9 10; do
                [ -f /run/display/wayland-$DISTRO_PREFIX-1.lock ] && break
                sleep 1
            done
        fi
        ;;
        *)
            exit 1
            ;;
    esac
}

if [ -z "$(ubuchroot_ssh_pid)" ]; then # first start
    if [ "$(whoami)" != "root" ]; then
        print_info "chroot not ready, run me as root"
        exit 10
    else
        run_qxcompositor $1
        if [ "$1" = "qxcompositor" ]; then # just open shell
            ./chroot.sh
        else
            ./chroot.sh sudo --login --user=$USER_NAME "/usr/share/ubuchroot/start.sh $@"
        fi
    fi
else # chroot ready, ssh to it
    run_qxcompositor $1
    if [ "$1" = "qxcompositor" ]; then
        ./chroot.sh
    elif [ "$1" = "xwayland" ]; then
        ubuchroot_ssh_tty "/usr/share/ubuchroot/start.sh $@"
    else
        ubuchroot_ssh "/usr/share/ubuchroot/start.sh $@"
    fi   
fi

