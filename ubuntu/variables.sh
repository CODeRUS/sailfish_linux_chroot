#!/bin/sh
[ -n "$VARIABLES_SH" ] && return
export "VARIABLES_SH=1"

export IMG_SIZE=3900M
export TARGET_URL=https://cdimage.ubuntu.com/ubuntu-base/releases/22.04/release/ubuntu-base-22.04.5-base-amd64.tar.gz
export CHROOT_SRC=ubuntu-22.04-amd64.ext4
export DISTRO=ubuntu
export DISTRO_PREFIX=ubu
export USER_NAME=user
export SSH_PORT=2228
# Change to "set -x" for debugging
export TRACE_CMD="set +x"
export CHROOT_DIR="/.$DISTRO"
# 1 = read-only parentroot (disable writing to host root), 0 = writable (default)
export PARENTROOT_READONLY=0
export ENABLE_AUDIO=0 # don't use
export SYNC_XKEYBOARD=1 # .xkeyboard_synced
export QXCOMPOSITOR_PORTRAIT=0
export CHROMIUM_MATCHBOX_KEYBOARD=0

print_info() {
    printf '\n\033[93m=== %s ===\033[0m\n\n' "$1"
}

print_msg() {
    printf '\n\033[93m%s\033[0m\n\n' "$1"
}

# shell_quote: POSIX replacement for printf '%q '
shell_quote() {
    for arg in "$@"; do
        printf "'"
        printf '%s' "$arg" | sed "s/'/'\\\\''/g"
        printf "' "
    done
}
