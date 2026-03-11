#!/bin/sh

set -e
cd $(dirname $(readlink -f $0))
. ./variables.sh
eval $TRACE_CMD
. ../common/create.sh

ubuchroot_createsh
ubuchroot_createsh_install_helper

print_info "Image created"

