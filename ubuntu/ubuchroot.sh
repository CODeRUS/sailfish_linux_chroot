#!/bin/sh
set -e

export _PWD=$PWD
# UBCHROOT_PATH is replaced with actual path when installed
if [ -d "UBCHROOT_PATH" ] 2>/dev/null; then
    cd "UBCHROOT_PATH"
else
    cd "$(dirname "$(readlink -f "$0")")"
fi

# Parse --read-only-parentroot early so it's set before chroot
for arg in "$@"; do
    case "$arg" in
        --read-only-parentroot|-r)
            export PARENTROOT_READONLY=1
            break
            ;;
    esac
done

if [ $# -eq 0 ]; then
    ./chroot.sh --open-dir $_PWD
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
            echo "  --read-only-parentroot, -r  Mount host root read-only (disable writing from chroot)"
            DID_RUN=1
            break
            ;;
        "--")
            shift
            ./chroot.sh --open-dir $_PWD $@
            DID_RUN=1
            break
            ;;
        *)
            ./chroot.sh --open-dir $_PWD $@
            DID_RUN=1
            break
            ;;
        esac
    done
    [ "$DID_RUN" -eq 0 ] && ./chroot.sh --open-dir $_PWD
fi

