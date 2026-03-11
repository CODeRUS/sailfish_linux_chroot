#!/bin/sh

if [ "$1" = "shell" ]; then # executed always in fingerterm
    shift
    ./chroot.sh $1
    exec sh
else
    ./start.sh "$@"
fi
