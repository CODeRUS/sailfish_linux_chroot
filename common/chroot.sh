#!/bin/sh
set -e

. ./variables.sh
. ./common.sh
eval $TRACE_CMD

[ -f .closing ] && print_info "still closing!" && exit 1

# dirty hack to change working directory in chroot
CD_FILE="/dev/shm/ubuchroot-$DISTRO_PREFIX-cd"
/bin/rm -f $CD_FILE

AS_ROOT=0
ARGS=""
while [ $# -gt 0 ]; do
    case $1 in
        "--open-dir")
            DIR=$2
            shift 2
            case "$DIR" in
                "$HOST_HOME_DIR"*)
                    DIR=$(echo "$DIR" | sed "s|^$HOST_HOME_DIR|/home/host-user|")
                    ;;
                /*)
                    DIR="/parentroot$DIR"
                    ;;
            esac
            export SSHD_CD_DIR="$DIR"
            echo "cd $DIR" > $CD_FILE
            chmod a+rwx $CD_FILE
            chown 100000:100000 $CD_FILE
        ;;
        "--as-root")
            shift
            [ "$(whoami)" = "root" ] && AS_ROOT=1
        ;;
        *)
            break
        ;;
    esac
done

[ -z "$ARGS" ] && ARGS=$(echo "$@" | sed "s|$HOST_HOME_DIR|/home/host-user|g")

if [ -z "$(ubuchroot_ssh_pid)" ] || [ "$AS_ROOT" -eq 1 ]; then # first start
    if [ "$(whoami)" != "root" ]; then
        print_info "chroot not ready, run me as root"
        exit 10
    else # root
        MOUNTS=$(mount | grep $CHROOT_DIR | wc -l)
        if [ "$AS_ROOT" -eq 1 ] && [ $MOUNTS -gt 5 ]; then 
            # already mounted, just chroot with arguments
            ubuchroot_chroot /usr/share/ubuchroot/chroot.sh $ARGS
        else
            if [ $MOUNTS -gt 0 ]; then
                print_info "$CHROOT_DIR partially mounted or ssh server is not started"
                ./close.sh
            else
                ubuchroot_mount_img
                ubuchroot_mount
                if [ "$AS_ROOT" -eq 1 ]; then
                    ubuchroot_prepare_and_chroot /usr/share/ubuchroot/chroot.sh $ARGS
                elif [ -n "$ARGS" ]; then
                    # Run command directly in chroot, bypass ssh (avoids hang on su/ssh in devel-su)
                    ubuchroot_prepare_and_chroot /usr/share/ubuchroot/chroot.sh sudo --login --user=$USER_NAME $ARGS
                else
                    ubuchroot_prepare_and_chroot /usr/share/ubuchroot/chroot.sh true
                    ubuchroot_wait_for_ssh || exit 1
                    ubuchroot_ssh $ARGS
                fi
                ubuchroot_cleanup          
            fi
        fi
    fi
else # chroot ready, ssh to it
    ubuchroot_ssh $ARGS
fi

