#!/usr/bin/env bash
# ==============================================================================
# LPS / UFRJ - 02_install_base.sh
# Debian 13 (Trixie) - Base Utilities, Storage (NFS market_place) & LDAP NSS
# Target Host: SLURM Master Node (slurm-server)
# ==============================================================================
# NOTE: No Kerberos and No /home mounts on the SLURM Controller!
# This node only resolves LDAP account names/UIDs for Slurm and mounts
# /mnt/market_place for cluster-wide slurm.conf/munge.key distribution.
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="$(dirname "$SCRIPT_DIR")"

# Carregar variáveis do config.env
if [ -f "$WORK_DIR/config.env" ]; then
    # shellcheck disable=SC1091
    source "$WORK_DIR/config.env"
fi

LDAP_SERVER="${LDAP_SERVER:-ldap://auth-server.lps.ufrj.br}"
LDAP_BASE_DN="${LDAP_BASE_DN:-dc=lps,dc=ufrj,dc=br}"
NFS_MARKETPLACE="${NFS_MARKETPLACE:-10.1.1.202:/volume1/market_place}"

echo "=============================================================================="
echo "📦 [Step 2/5] Installing Base Utilities, NFS market_place & LDAP NSS (Debian 13)"
echo "=============================================================================="

export DEBIAN_FRONTEND=noninteractive

# 1. Kernel panic constraints
echo "⚙️ Configuring kernel constraints..."
if ! grep -q "vm.panic_on_oom" /etc/sysctl.conf 2>/dev/null; then
    cat << 'EOF' >> /etc/sysctl.conf
vm.panic_on_oom=1
kernel.panic=10
EOF
fi
sysctl -p 2>/dev/null || true

# 2. Package updates and essential utilities
apt-get update -y
apt-get install -y \
    locales \
    nfs-common \
    htop screen tmux rsync curl wget vim git ufw \
    python3 python3-pip python3-typer python3-rich python-is-python3 \
    debconf-utils

# Configure and generate UTF-8 locales
echo "🌐 Configuring system locales (en_US.UTF-8, pt_BR.UTF-8)..."
sed -i 's/^# *\(en_US.UTF-8 UTF-8\)/\1/' /etc/locale.gen 2>/dev/null || true
sed -i 's/^# *\(pt_BR.UTF-8 UTF-8\)/\1/' /etc/locale.gen 2>/dev/null || true
locale-gen 2>/dev/null || true
update-locale LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 2>/dev/null || true

# Prevent macOS/remote SSH clients from pushing invalid LC_CTYPE=UTF-8 into Linux sessions
if [ -f /etc/ssh/sshd_config ]; then
    sed -i 's/^[[:space:]]*AcceptEnv/#AcceptEnv/' /etc/ssh/sshd_config
    if [ ! -f /.dockerenv ]; then
        systemctl reload ssh 2>/dev/null || systemctl reload sshd 2>/dev/null || true
    fi
fi

# 3. Resilient NFS Mount for /mnt/market_place in /etc/fstab
echo "💾 Configuring NFS market_place mount with boot hang protection (_netdev,nofail)..."
mkdir -p /mnt/market_place

add_fstab_entry() {
    local share="$1"
    local mountpoint="$2"
    if ! grep -qs "$mountpoint" /etc/fstab; then
        echo "$share $mountpoint nfs _netdev,nofail,rsize=32768,wsize=32768,bg,intr,sync 0 0" >> /etc/fstab
        echo "   + Added $mountpoint"
    fi
}

add_fstab_entry "$NFS_MARKETPLACE" "/mnt/market_place"
mount -a 2>/dev/null || true

# 4. Silent Debconf Preseeding for LDAP NSS Name Resolution
echo "🤫 Preseeding Debconf for silent LDAP NSS name resolution..."
cat <<EOF | debconf-set-selections
nslcd nslcd/ldap-uris string $LDAP_SERVER
nslcd nslcd/ldap-base string $LDAP_BASE_DN
EOF

apt-get install -y -o Dpkg::Options::="--force-confdef" -o Dpkg::Options::="--force-confold" \
    libnss-ldapd libpam-ldapd nslcd

# 5. Configure nsswitch.conf so Slurm can resolve LDAP users/groups
echo "⚙️ Configuring /etc/nsswitch.conf for LDAP name resolution..."
sed -i 's/^passwd:.*/passwd:         files systemd ldap/' /etc/nsswitch.conf
sed -i 's/^group:.*/group:          files systemd ldap/' /etc/nsswitch.conf
sed -i 's/^shadow:.*/shadow:         files ldap/' /etc/nsswitch.conf

# 6. Deploy nslcd.conf if provided
if [ -f "$WORK_DIR/files/nslcd.conf" ]; then
    cp "$WORK_DIR/files/nslcd.conf" /etc/nslcd.conf
    sed -i "s|ldap://auth-server.lps.ufrj.br|$LDAP_SERVER|g" /etc/nslcd.conf
    sed -i "s|dc=lps,dc=ufrj,dc=br|$LDAP_BASE_DN|g" /etc/nslcd.conf
    chown root:nslcd /etc/nslcd.conf 2>/dev/null || true
    chmod 640 /etc/nslcd.conf
fi

# 7. Configure Timesyncd (NTP)
if [ -f "$WORK_DIR/files/timesyncd.conf" ]; then
    cp "$WORK_DIR/files/timesyncd.conf" /etc/systemd/timesyncd.conf
fi

# 8. Restart name resolution and system services
if [ ! -f /.dockerenv ]; then
    systemctl enable nslcd 2>/dev/null || true
    systemctl restart nslcd || true
    systemctl enable systemd-timesyncd 2>/dev/null || true
    systemctl restart systemd-timesyncd 2>/dev/null || true
fi

echo "✅ Base utilities, NFS market_place, and LDAP NSS configured successfully!"
