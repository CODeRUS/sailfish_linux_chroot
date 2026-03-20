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
. ./variables.sh
eval $TRACE_CMD

export ON_DEVICE=0
if [ -f /etc/sailfish-release ] && [ ! -f /.chroot ] || [ -f /parentroot/etc/sailfish-release ]; then
    ON_DEVICE=1
fi

export HOST_USER="$(logname 2>/dev/null)"
if [ -z "$HOST_USER" ]; then
    HOST_USER="$(loginctl --no-legend list-users | awk '!/root/ {print $2}' | head -n1)"
fi
export HOST_HOME_DIR=/home/$HOST_USER

export separate_filesystem=1
[ -d "$CHROOT_SRC" ] && separate_filesystem=0
[ "$separate_filesystem" = "1" ] && fuser_mnt_opt="--mount"

# fuser wrapper: busybox lacks -v and --ismountpoint; emulate with fuser -m + /proc
ubuchroot_fuser_v() {
    if fuser -v $fuser_mnt_opt --ismountpoint $CHROOT_DIR 2>/dev/null; then
        return 0
    fi
    pids=$(fuser -m $CHROOT_DIR 2>/dev/null) || return 1
    for pid in $pids; do
        [ -r /proc/$pid/comm ] 2>/dev/null || continue
        comm=$(cat /proc/$pid/comm 2>/dev/null)
        user=$(stat -c %U /proc/$pid 2>/dev/null || echo "?")
        printf '%s\t%s\t...\t%s\n' "$user" "$pid" "$comm"
    done
}

ubuchroot_fuser_kill() {
    if fuser -kv $fuser_mnt_opt --ismountpoint $CHROOT_DIR 2>/dev/null; then
        return 0
    fi
    fuser -km $CHROOT_DIR 2>/dev/null || true
}

# Warning: "Last login .. pts" message in device but not in ssh (util-linux 2.33+git1)
ubuchroot_host_user_exe() {
    if [ "$(whoami)" = "root" ]; then
        su $HOST_USER -l -c "$@"
    else
        $@
    fi
}

ubuchroot_host_dconf() {
    LANG=C su $HOST_USER -l -c "dconf read $1" | grep -v "Last login" || true
}

ubuchroot_pkcon() {
    # When package is already installed, pkcon's exit code can be:
    # 4: ubuntu 20.04 (same as when it can't find package)
    # 0: sailfish 3.3.0.x
    # 7: sailfish 3.4.0.x
    # Sounds like a fun
    if [ "$ON_DEVICE" = "1" ]; then
        pkcon "$@" || [ $? -eq 7 ] && true
    else
        pkcon "$@" || [ $? -eq 4 ] && true
	fi
}

#warning: avoid double nested calls
ubuchroot_ssh() {
    if [ $# -gt 0 ]; then
        case "$1" in
            /usr/share/ubuchroot/start.sh*)
                remote_cmd="$@"
                ;;
            *)
                # Run in login shell so PATH (e.g. ~/bin) is set for commands like agent
                if [ -n "$SSHD_CD_DIR" ]; then
                    _cmd="cd \"$SSHD_CD_DIR\" && . ~/.${DISTRO_PREFIX}rc && $*"
                else
                    _cmd=". ~/.${DISTRO_PREFIX}rc && $*"
                fi
                remote_cmd="exec bash -l -c $(shell_quote "$_cmd")"
                ;;
        esac
        
        if [ "$(whoami)" = "root" ]; then
            sudo --login --user=$HOST_USER -- ssh -t -p $SSH_PORT -o StrictHostKeyChecking=no $USER_NAME@localhost "$remote_cmd"
        else
            ssh -t -p $SSH_PORT -o StrictHostKeyChecking=no $USER_NAME@localhost "$remote_cmd"
        fi
    else
        if [ -n "$SSHD_CD_DIR" ]; then
            ubuchroot_host_user_exe "ssh -t -p $SSH_PORT -o StrictHostKeyChecking=no $USER_NAME@localhost 'cd \"$SSHD_CD_DIR\" && . ~/.${DISTRO_PREFIX}rc && exec bash -l'"
        else
            ubuchroot_host_user_exe "ssh -p $SSH_PORT -o StrictHostKeyChecking=no $USER_NAME@localhost"
        fi
    fi
}

ubuchroot_ssh_tty() {
    ubuchroot_host_user_exe "ssh -t -p $SSH_PORT -o StrictHostKeyChecking=no $USER_NAME@localhost $(shell_quote $@)"
}

ubuchroot_wait_for_ssh() {
    print_info "Waiting for sshd..."
    for i in 1 2 3 4 5 6 7 8 9 10; do
        if ubuchroot_host_user_exe "ssh -p $SSH_PORT -o ConnectTimeout=2 -o StrictHostKeyChecking=no -o BatchMode=yes $USER_NAME@localhost true" 2>/dev/null; then
            return 0
        fi
        sleep 1
    done
    print_info "sshd failed to start"
    return 1
}

ubuchroot_prepare_and_chroot() {
    [ -f .closing ] && print_info "still closing!" && exit 1
    
    rsync -a $(readlink -f /etc/resolv.conf) $CHROOT_DIR/etc/
    rsync -a scripts/*.sh $CHROOT_DIR/usr/share/ubuchroot/
    rsync -a variables.sh $CHROOT_DIR/usr/share/ubuchroot/
    chmod a+x $CHROOT_DIR/usr/share/ubuchroot/*
    rsync -a scripts/dot"$DISTRO_PREFIX"rc $CHROOT_DIR/home/$USER_NAME/."$DISTRO_PREFIX"rc
    HOSTNAME="$(hostname)"
    if ! grep -q $HOSTNAME $CHROOT_DIR/etc/hosts ; then
        echo "127.0.1.1 $HOSTNAME" >> $CHROOT_DIR/etc/hosts
    fi 
    #ssh-copy-id -o StrictHostKeyChecking=no  -i $HOST_HOME_DIR/.ssh/id_rsa.pub $USER_NAME@localhost -p $SSH_PORT

    if [ ! -f "$HOST_HOME_DIR/.ssh/id_rsa.pub" ]; then
        ubuchroot_host_user_exe "ssh-keygen -t rsa -N '' -f ~/.ssh/id_rsa"
    fi

    if ! grep -q "$(cat $HOST_HOME_DIR/.ssh/id_rsa.pub)" $CHROOT_DIR/home/$USER_NAME/.ssh/authorized_keys ; then
        cat $HOST_HOME_DIR/.ssh/id_rsa.pub >> $CHROOT_DIR/home/$USER_NAME/.ssh/authorized_keys
    fi

    # Make sure ChrootDirectory has right permissions to meet sshd requirements
    if [ "$(stat -c "%a %G:%U" $CHROOT_DIR)" != "755 root:root" ]; then
        chown root:root $CHROOT_DIR
        chmod 755 $CHROOT_DIR
    fi
    
    if [ -f $CHROOT_DIR/usr/share/ubuchroot/.create_finished ] && [ "$ON_DEVICE" = "0" ]; then
        # use same uid and gid as in host
        userInfo="$(getent passwd $HOST_USER)"
        uid=$(echo "$userInfo" | cut -d: -f3)
        gid=$(echo "$userInfo" | cut -d: -f4)
        chroot $CHROOT_DIR usermod -u $uid $USER_NAME 2>/dev/null
        chroot $CHROOT_DIR groupmod -g $uid $USER_NAME || true
    fi

    if [ "$ON_DEVICE" = "1" ] && [ ! -f .screen_dimensions_set ]; then
        WIDTH="$(ubuchroot_host_dconf /lipstick/screen/primary/width)"
        HEIGHT="$(ubuchroot_host_dconf /lipstick/screen/primary/height)"
        if [ -n "$WIDTH" ]; then
            ubuchrootrc_sed "/^export DISPLAY_WIDTH=/s|=.*|=$WIDTH|"
            ubuchrootrc_sed "/^export DISPLAY_HEIGHT=/s|=.*|=$HEIGHT|"
            touch .screen_dimensions_set
        fi
    fi

    # hw keyboard
    if [ "$ON_DEVICE" = "1" ] && [ -f configs/setxkbmap.desktop ] && [ "$SYNC_XKEYBOARD" = "1" ] && [ -d $CHROOT_DIR/usr/share/X11/xkb ] && [ ! -f .xkeyboard_synced ] && [ -f $CHROOT_DIR/usr/share/ubuchroot/.create_finished ]; then
        /bin/cp -rf /usr/share/X11/xkb $CHROOT_DIR/usr/share/X11/
        XKB_LAYOUT="$(ubuchroot_host_dconf /desktop/lipstick-jolla-home/layout)"
        XKB_MODEL="$(ubuchroot_host_dconf /desktop/lipstick-jolla-home/model)"
        XKB_RULES="$(ubuchroot_host_dconf /desktop/lipstick-jolla-home/rules)"
        XKB_OPTIONS="$(ubuchroot_host_dconf /desktop/lipstick-jolla-home/options)"
        # default values
        : "${XKB_LAYOUT:=us}"
        : "${XKB_MODEL:=jollasbj}"
        : "${XKB_RULES:=evdev}"
        SETXKBMAP="setxkbmap -layout $XKB_LAYOUT -rules $XKB_RULES -model $XKB_MODEL -option $XKB_OPTIONS"
        mkdir -p $CHROOT_DIR/home/$USER_NAME/.config/autostart/
        print_info "set xkeyboard config in ~/.config/autostart/setxkbmap.desktop"
        # FIXME
        sed "/^Exec=/s|=.*|=$SETXKBMAP|" configs/setxkbmap.desktop > $CHROOT_DIR/home/$USER_NAME/.config/autostart/setxkbmap.desktop
        chown -R 100000:100000 $CHROOT_DIR/home/$USER_NAME/.config/autostart/
        touch .xkeyboard_synced
    fi
    
    # qt5-qttools-qdbus
    if [ "$ON_DEVICE" = "1" ] && [ "$SAILFISH_KEYBOARD" = "1" ]; then
        maliitAddress="$(qdbus org.maliit.server /org/maliit/server/address org.freedesktop.DBus.Properties.Get org.maliit.Server.Address address)"
        ubuchrootrc_sed "/^export MALIIT_SERVER_ADDRESS=/s|=.*|=$maliitAddress|"
    fi
    
    ubuchroot_chroot "$@"
}

ubuchroot_chroot() {
    [ -f .closing ] && print_info "still closing!" && exit 1
    
    print_info "chrooting $CHROOT_DIR"
    
    CHROOT_PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/usr/games:/usr/local/games
    
    if [ $# -eq 1 ] && [ "$1" = "/usr/share/ubuchroot/chroot.sh" ]; then
       chroot $CHROOT_DIR /usr/bin/env -i \
            HOME=/root TERM="$TERM" PS1='[\u@'$DISTRO_PREFIX'-chroot: \w]# ' \
            PATH=$CHROOT_PATH \
            /bin/bash --login /usr/share/ubuchroot/chroot.sh
    else
        if [ $# -gt 0 ]; then
            chroot $CHROOT_DIR /usr/bin/env -i \
                HOME=/root TERM="$TERM" PS1='[\u@'$DISTRO_PREFIX'-chroot: \w]# ' \
                PATH=$CHROOT_PATH \
                /bin/bash --login -c "$(shell_quote $@)"
        else
            chroot $CHROOT_DIR /usr/bin/env -i \
                HOME=/root TERM="$TERM" PS1='[\u@'$DISTRO_PREFIX'-chroot: \w]# ' \
                PATH=$CHROOT_PATH \
                /bin/bash --login
        fi
    fi
}

ubuchroot_mount() {
    [ -f .closing ] && print_info "still closing!" && exit 1
    
    [ ! -d $CHROOT_DIR ] && mkdir $CHROOT_DIR
    mount --bind /dev $CHROOT_DIR/dev
    mount --bind -o mode=620 /dev/pts $CHROOT_DIR/dev/pts
    mount --bind /dev/shm $CHROOT_DIR/dev/shm
    mount --bind /sys $CHROOT_DIR/sys
    mount --bind /proc $CHROOT_DIR/proc
    if [ "${PARENTROOT_READONLY:-0}" = "1" ]; then
        mount --bind --make-slave --read-only / $CHROOT_DIR/parentroot
    else
        mount --bind --make-slave / $CHROOT_DIR/parentroot
    fi
    mount --bind --make-slave $HOST_HOME_DIR $CHROOT_DIR/home/host-user
    mount --bind /tmp $CHROOT_DIR/tmp

    if [ -d pkgs/ ]; then
        mkdir -p $CHROOT_DIR/pkgs
        mount --bind --make-slave pkgs/ $CHROOT_DIR/pkgs
    fi

    if [ "$ON_DEVICE" = "1" ]; then
        # wayland
        mount --bind /run/display $CHROOT_DIR/run/display

        # libhybris
        if [ -d /system ]; then
            mkdir -p $CHROOT_DIR/system
            mount --bind --make-slave --read-only /system $CHROOT_DIR/parentroot/system
            if [ -L /vendor ]; then
                [ -d $CHROOT_DIR/vendor ] && [ ! -L $CHROOT_DIR/vendor ] && rmdir $CHROOT_DIR/vendor || true
                /bin/cp -df /vendor $CHROOT_DIR/
            elif [ -d /vendor ]; then
                [ -L $CHROOT_DIR/vendor ] && unlink $CHROOT_DIR/vendor || true
                mkdir -p $CHROOT_DIR/vendor
                mount --bind --make-slave --read-only /vendor $CHROOT_DIR/vendor
            fi
        fi

        # audio muted by default
        if [ "$ENABLE_AUDIO" = "1" ] && [ -d $CHROOT_DIR/run/user/100000 ]; then
            mkdir -p $CHROOT_DIR/run/user/100000/pulse
            mount --bind /run/user/100000/pulse $CHROOT_DIR/run/user/100000/pulse
            mount --bind /var/lib/dbus $CHROOT_DIR/var/lib/dbus
            if [ -d $CHROOT_DIR/home/$USER_NAME/.config/pulse ]; then
                mount -o bind,ro $HOST_HOME_DIR/.config/pulse $CHROOT_DIR/home/$USER_NAME/.config/pulse
            fi
        fi
        # If mounted image is stored in sdcard then --rbind triggers some kind of bug in kernel or umount tool so it's impossible to release loopX device.
        #mount --rbind --make-slave /run/media/$HOST_USER $CHROOT_DIR/media/sdcard || true
        if [ -d /run/media/$HOST_USER ]; then
            for dir in $(ls /run/media/$HOST_USER); do
                if mountpoint --quiet "/run/media/$HOST_USER/$dir" ; then
                    mkdir -p $CHROOT_DIR/media/sdcard/$dir
                    mount --bind --make-slave "/run/media/$HOST_USER/$dir" $CHROOT_DIR/media/sdcard/$dir || true
                fi
            done
        fi
    fi
}

# /var/run -> /run
ubuchroot_cleanup_procs() {
    if [ -f $CHROOT_DIR/run/sshd.pid ]; then
        ubuchroot_kill "$(cat $CHROOT_DIR/run/sshd.pid)" || true
        # even with -f (force) it can still fails with "No such file or directory" error (busybox v1.31.0)
        /bin/rm -f $CHROOT_DIR/run/sshd.pid || true
    fi

    if [ -f $CHROOT_DIR/run/dbus/pid ]; then
        ubuchroot_kill "$(cat $CHROOT_DIR/run/dbus/pid)"
        /bin/rm -f $CHROOT_DIR/run/dbus/pid || true
    fi

    if [ -f $CHROOT_DIR/run/display/wayland-$DISTRO_PREFIX-1.lock ]; then
        # kill easyshell and Xwayland otherwise fuser will show lipstick as process which belongs to chroot
        ubuchroot_kill "$(ubuchroot_easyshell_pid)" || true
        ubuchroot_kill "$(ubuchroot_qxcompositor_pid)" || true
        /bin/rm -f $CHROOT_DIR/run/display/wayland-$DISTRO_PREFIX-1.lock || true
    fi
    /bin/rm -f $CHROOT_DIR/run/display/wayland-$DISTRO_PREFIX-1 || true
    
    # In case easyshell crash, kill Xwayland
    xwayland_pid=$(ubuchroot_fuser_v 2>&1 | awk '/Xwayland/ {print $2}' || true)
    ubuchroot_kill "$xwayland_pid"

    if [ -f $CHROOT_DIR/tmp/.X0-lock ]; then
        /bin/rm -f $CHROOT_DIR/tmp/.X0-lock || true
    fi
    
    sleep 1
    
    if ubuchroot_fuser_v 2>&1 | grep -q lipstick; then
        print_info "Don't kill lipstick.."
        return 1
    fi
    
    print_info "killing:"
    ubuchroot_fuser_kill
    sleep 1
}

ubuchroot_umount() {
    if [ -d $CHROOT_DIR/media/sdcard/ ] && [ "$(ls $CHROOT_DIR/media/sdcard/ | wc -w)" -gt 0 ]; then
        umount $CHROOT_DIR/media/sdcard/*  || true
        rmdir $CHROOT_DIR/media/sdcard/* || true
    fi
    umount -dR $CHROOT_DIR || true
    for dir in $(mount | grep $CHROOT_DIR | cut -f 3 -d" " | sort -r); do
        print_info "unmounting $dir"
        if [ "$1" = "force" ]; then
            umount -flR $CHROOT_DIR || true
        else
            umount -R $dir || true
        fi
    done

    if mountpoint -q $CHROOT_DIR; then
        ubuchroot_fuser_kill
        umount -dR $CHROOT_DIR || true
    fi
}

# Clean up
ubuchroot_cleanup() {
    if ! mountpoint -q $CHROOT_DIR ; then
        print_info "$CHROOT_DIR not mounted"
        return 0
    fi
    print_info "closing begin"
    touch .closing
    
    print_info "Active processes: "
    ubuchroot_fuser_v 2>&1 | grep -ve USER -ve '^$' || true
    if [ "$1" = "force" ]; then
        ubuchroot_cleanup_procs
        ubuchroot_umount
        sleep 1
        CNT="$(ubuchroot_fuser_v 2>/dev/null | wc -l)"
        if [ $CNT -gt 0 ]; then
            ubuchroot_cleanup_procs
            print_info "$CHROOT_DIR busy!\nDo you want to force unmount (y/N)?"
            read yn
            case "$yn" in
                [yY]*)
                    ubuchroot_umount force
                    ;;
                *)
                    ubuchroot_umount
                    ;;
            esac
        fi
    else
        # unmount only if nothing was started by the user
        CNT="$(ubuchroot_fuser_v 2>/dev/null | wc -l)"
        if [ $CNT -gt 1 ]; then
            # mount, unionfs, #dbus-daemon (dbus-launch), sshd, systemd-logind ?
            RES="$(ubuchroot_fuser_v 2>&1 || true)"
            if [ $CNT -eq 5 -a -n "$(echo "$RES" | grep 'unionfs.*easyshell.*Xwayland')" ] || \
               [ $CNT -eq 4 -a -n "$(echo "$RES" | grep 'unionfs.*systemd-logind')" ] || \
               [ $CNT -eq 3 -a -n "$(echo "$RES" | grep 'unionfs')" ] || \
               [ $CNT -le 2 ]; then
                ubuchroot_cleanup_procs
                ubuchroot_umount
            else
                print_info "chroot in use"
            fi
        else # only mount
            ubuchroot_cleanup_procs
            ubuchroot_umount
        fi    
    fi

    if [ -z "$(mount | grep $CHROOT_DIR)" ]; then
        print_info "Unmount completed"
    fi

    if [ -f "$CHROOT_SRC" ] && [ -n "$(losetup --associated $CHROOT_SRC)" ]; then
        print_info "$CHROOT_SRC still in use!"
    fi
    
    rm -f .closing
    print_info "closing end"
    # TODO notification?
}

ubuchroot_mount_img() {
    mkdir -p $CHROOT_DIR
    if [ "$separate_filesystem" = "1" ]; then
        mount -t ext4 -o loop,noatime $CHROOT_SRC $CHROOT_DIR
    else
        mount -o bind,noatime --make-slave $CHROOT_SRC $CHROOT_DIR
    fi
}

# busybox pgrep lacks -u; use ps for user-filtered process search
ubuchroot_pgrep_u() {
    ps -o pid= -o user= -o args= 2>/dev/null | grep -F "$2" | awk -v u="$1" '$2==u {print $1; exit}'
}

ubuchroot_ssh_pid() {
    pid=$(ps -o pid= -o user= -o args= 2>/dev/null | grep "sshd -p $SSH_PORT" | awk '$2=="root" {print $1; exit}')
    [ -z "$pid" ] && return
    kill -0 "$pid" 2>/dev/null && echo "$pid"
}

ubuchroot_qxcompositor_pid() {
    ubuchroot_pgrep_u "$HOST_USER" "qxcompositor --wayland-socket-name ../../display/wayland-$DISTRO_PREFIX-1"
}

ubuchroot_easyshell_pid() {
    pgrep -f "easyshell --wayland-socket-name ../../display/wayland-$DISTRO_PREFIX-1" 2>/dev/null || pgrep "easyshell" 2>/dev/null
}

ubuchroot_kill() {
    [ -z "$1" ] && return
    
    kill "$1" 2>/dev/null || true
    for i in 1 2 3 4 5; do
        kill -0 "$1" 2>/dev/null && sleep 1 && continue || return 0
    done
    kill -9 "$1" 2>/dev/null || true
}

ubuchrootrc_sed() {
    sed -i "$@" scripts/dot"$DISTRO_PREFIX"rc
    sed -i "$@" $CHROOT_DIR/home/$USER_NAME/."$DISTRO_PREFIX"rc
}

ubuchroot_install_desktop() {
    [ "$ON_DEVICE" != "1" ] && return
    
    if [ -f "$HOST_HOME_DIR/.local/share/applications/mimeinfo.cache" ]; then
        print_info "Dirty hack detected, x-scheme-handler/https will not work correctly!"
        sleep 3
    fi
            
    ICON="$(echo "$1" | sed 's|desktop$|png|')"
    cd desktop
    ICONS=$(find -name "$ICON" | cut -c3-)
    for ICON_PATH in $ICONS; do
        mkdir -p $(dirname /usr/share/$ICON_PATH)
        /bin/cp -f $ICON_PATH /usr/share/$ICON_PATH
        ubuchroot_add_to_copied "/usr/share/$ICON_PATH" ../.copied
    done
    cd -
    
    INSTALL_PATH=/usr/local/share/applications/
    grep -q '^MimeType' "desktop/$1" && INSTALL_PATH=/usr/share/applications
    ROOT_CMD="${ROOT_CMD:-devel-su }"
    sed -e "s|UBCHROOT_PATH|$PWD|g" -e "s|ROOT_CMD|$ROOT_CMD|g" "desktop/$1" > "$INSTALL_PATH/$1"
    ubuchroot_add_to_copied "$INSTALL_PATH/$1"
    print_info "Installing $1 in $INSTALL_PATH"
    update-desktop-database 2>&1 | grep -v x-maemo-highlight || true
}

ubuchroot_add_to_copied() {
    COPIED_FILE="${2:-.copied}"
    if ! grep -q "^$1$" $COPIED_FILE; then
        echo "$1" >> $COPIED_FILE
    fi
}

# package, url
ubuchroot_add_repo_and_install() {
    CURRENT_RELEASE="$(ssu re | pcregrep -o1 '([\d\.]+)')"
    print_info "$1 could not be installed. Do you want to add temp repo: $2/sailfishos_$CURRENT_RELEASE and try again? [Y/n]"
    read yn
    case "$yn" in [nN]*) exit 1 ;; esac
    ssu ar "$DISTRO_PREFIX"_"$1"_tmp $2/sailfishos_$CURRENT_RELEASE/armv7hl/
    pkcon refresh
    ubuchroot_pkcon install -y $1
    ssu rr "$DISTRO_PREFIX"_"$1"_tmp
}

