#!/bin/sh
# Install agent script to host system. Runs ubuchroot agent in current directory.
# Run as root: sh install-agent-host.sh
# Or: ssh tbj-root "cd sailfish_linux_chroot/ubuntu && sh install-agent-host.sh"

set -e

if [ "$(whoami)" != "root" ]; then
    echo "Run as root"
    exit 1
fi

# Update sudoers to include agent
[ -f ../common/setup-sudo-nopasswd.sh ] && sh ../common/setup-sudo-nopasswd.sh "$(pwd)"

AGENT_SCRIPT='/usr/local/bin/agent'

cat > "$AGENT_SCRIPT" << 'EOF'
#!/bin/sh
# agent - launch ubuchroot agent in current directory
exec sudo /usr/local/bin/ubuchroot.sh --open-dir "$PWD" agent
EOF

chmod 755 "$AGENT_SCRIPT"
echo "Installed $AGENT_SCRIPT"
