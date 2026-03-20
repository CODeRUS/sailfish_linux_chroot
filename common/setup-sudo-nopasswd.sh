#!/bin/sh
# Configure NOPASSWD for defaultuser to run ubuchroot without password.
# Run as root: ./setup-sudo-nopasswd.sh [path-to-ubuntu-dir]
# Or: ssh tbj-root "cd sailfish_linux_chroot/ubuntu && ../common/setup-sudo-nopasswd.sh"

set -e

if [ "$(whoami)" != "root" ]; then
    echo "Run as root"
    exit 1
fi

SUDOERS_FILE=/etc/sudoers.d/ubuchroot
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
UBCHROOT_DIR="${1:-$SCRIPT_DIR/../ubuntu}"
CLOSE_SH="$(cd "$UBCHROOT_DIR" && pwd)/close.sh"

if [ ! -f "$CLOSE_SH" ]; then
    echo "close.sh not found at $CLOSE_SH"
    exit 1
fi

cat > "$SUDOERS_FILE" << EOF
# NOPASSWD for ubuchroot - no password when running as defaultuser
defaultuser ALL=(ALL) NOPASSWD: /usr/local/bin/ubuchroot.sh *
defaultuser ALL=(ALL) NOPASSWD: /usr/local/bin/agent
defaultuser ALL=(ALL) NOPASSWD: $CLOSE_SH
EOF

chmod 440 "$SUDOERS_FILE"
echo "Created $SUDOERS_FILE"
cat "$SUDOERS_FILE"
