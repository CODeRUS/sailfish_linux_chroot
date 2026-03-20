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
    print_msg "Usage: $0 (shell | close | agent | xfce4 | chromium-browser)"
    exit 1
fi

ubuchroot_uninstall_desktop() {
    [ "$ON_DEVICE" != "1" ] && return
    desktop="$1"
    INSTALL_PATH=/usr/local/share/applications/
    grep -q '^MimeType' "desktop/$desktop" 2>/dev/null && INSTALL_PATH=/usr/share/applications
    if [ -f "$INSTALL_PATH/$desktop" ]; then
        rm -f "$INSTALL_PATH/$desktop"
        print_info "Removed $INSTALL_PATH/$desktop"
    fi
    update-desktop-database 2>&1 | grep -v x-maemo-highlight || true
}

for opt in "$@"; do
    case "$opt" in
        "shell")
            ubuchroot_uninstall_desktop "$DISTRO_PREFIX-shell.desktop"
            ;;
        "close")
            ubuchroot_uninstall_desktop "$DISTRO_PREFIX-close.desktop"
            ;;
        "agent")
            ubuchroot_uninstall_desktop "$DISTRO_PREFIX-agent.desktop"
            ;;
        "xfce4")
            ubuchroot_uninstall_desktop "$DISTRO_PREFIX-xfce.desktop"
            ;;
        "chromium-browser")
            ubuchroot_uninstall_desktop "$DISTRO_PREFIX-chromium-browser.desktop"
            ;;
        *)
            print_info "Unknown option: $opt"
            ;;
    esac
done

print_info "Uninstall completed"
