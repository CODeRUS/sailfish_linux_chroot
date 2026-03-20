#!/bin/sh
set -e

export _PWD=$PWD
# UBCHROOT_PATH is replaced with actual path when installed
if [ -d "UBCHROOT_PATH" ] 2>/dev/null; then
    cd "UBCHROOT_PATH"
else
    cd "$(dirname "$(readlink -f "$0")")"
fi

# Parse options: --cd/-C, --read-only-parentroot
USE_OPEN_DIR=0
NARGS=""
while [ $# -gt 0 ]; do
    case $1 in
        --cd|-C)
            USE_OPEN_DIR=1
            shift
            ;;
        --read-only-parentroot|-r)
            export PARENTROOT_READONLY=1
            shift
            ;;
        *)
            NARGS="$NARGS $1"
            shift
            ;;
    esac
done
eval set -- $NARGS

_chroot_args() {
    if [ "$USE_OPEN_DIR" = "1" ]; then
        echo "--open-dir $_PWD"
    fi
}

if [ $# -eq 0 ]; then
    ./chroot.sh $( _chroot_args )
else
    DID_RUN=0
    while [ $# -gt 0 ]; do
        case $1 in
        "--close")
            shift
            ./close.sh
            DID_RUN=1
            break
            ;;
        "--read-only-parentroot"|"-r")
            shift
            ;;
        "-h"|"--help")
            echo "Usage: $(basename $0) [options] (--help | --close) [args]"
            echo "Options:"
            echo "  --cd, -C                   Open chroot in current directory"
            echo "  --read-only-parentroot, -r  Mount host root read-only (disable writing from chroot)"
            DID_RUN=1
            break
            ;;
        "--")
            shift
            ./chroot.sh $( _chroot_args ) $@
            DID_RUN=1
            break
            ;;
        *)
            ./chroot.sh $( _chroot_args ) $@
            DID_RUN=1
            break
            ;;
        esac
    done
    [ "$DID_RUN" -eq 0 ] && ./chroot.sh $( _chroot_args )
fi

