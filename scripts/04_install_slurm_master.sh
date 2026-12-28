#!/bin/bash
# ==============================================================================
# LPS / UFRJ - 04_install_slurm_master.sh
# Debian 13 (Trixie) - Master Controller (slurmctld) & Accounting (slurmdbd)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

if [ -f "$WORK_DIR/config.env" ]; then
    # shellcheck disable=SC1091
    source "$WORK_DIR/config.env"
fi

SLURM_BUILD_DIR="${SLURM_BUILD_DIR:-/mnt/market_place/slurm_build}"
SLURM_CLUSTER_NAME="${SLURM_CLUSTER_NAME:-caloba}"
SLURM_VERSION="${SLURM_VERSION:-24.11.1}"
SLURM_SRC_DIR="${SLURM_SRC_DIR:-${SLURM_BUILD_DIR}/slurm-${SLURM_VERSION}}"

echo "=============================================================================="
echo "⚡ [Step 4/5] Installing SLURM Master Daemons (slurmctld & slurmdbd)"
echo "   Cluster Name : $SLURM_CLUSTER_NAME"
echo "   SLURM Version: $SLURM_VERSION"
echo "=============================================================================="

export DEBIAN_FRONTEND=noninteractive

# 1. Install Munge as Master Key Generator
echo "🔐 Configuring Munge Master..."
apt-get update -y
apt-get install -y munge libmunge-dev libmunge2

if [ ! -f /etc/munge/munge.key ]; then
    mungekey --force 2>/dev/null || munge -n 2>/dev/null || true
fi
chown munge:munge /etc/munge/munge.key
chmod 400 /etc/munge/munge.key

if [ ! -f /.dockerenv ]; then
    systemctl enable munge || true
    systemctl restart munge || true
fi

# Publish munge.key to marketplace for worker nodes
if [ -d "$SLURM_BUILD_DIR" ]; then
    echo "💾 Publishing munge.key to $SLURM_BUILD_DIR/munge.key..."
    cp /etc/munge/munge.key "$SLURM_BUILD_DIR/munge.key"
    chmod 644 "$SLURM_BUILD_DIR/munge.key"
fi

# 2. Install SLURM Controller Packages
echo "📦 Installing SLURM packages..."
SLURM_PKG=$(find "$SLURM_BUILD_DIR" -maxdepth 1 -name "slurm-*.deb" 2>/dev/null | head -n 1 || true)
if [ -n "$SLURM_PKG" ] && [ -f "$SLURM_PKG" ]; then
    echo "   Using custom package from marketplace: $SLURM_PKG"
    dpkg -i --force-overwrite "$SLURM_PKG" || apt-get install -f -y
else
    echo "   Marketplace package not found. Installing official Debian slurmctld & slurmdbd..."
    apt-get install -y slurmctld slurmdbd slurm-client
fi

# 3. Create slurm system user and state directories
if ! id "slurm" &>/dev/null; then
    useradd -r -s /bin/false slurm || true
fi
mkdir -p /etc/slurm /etc/slurm/prolog.d /etc/slurm/epilog.d
mkdir -p /var/spool/slurm/ctld /var/spool/slurm/d /var/log/slurm
chown -R slurm:slurm /etc/slurm /var/spool/slurm /var/log/slurm

# 4. Deploy SLURM Master Configurations
echo "⚙️ Deploying slurm.conf and slurmdbd.conf..."
if [ -f "$WORK_DIR/files/slurm/slurm.conf" ]; then
    cp "$WORK_DIR/files/slurm/slurm.conf" /etc/slurm/slurm.conf
fi

if [ -f "$WORK_DIR/files/slurm/slurmdbd.conf" ]; then
    cp "$WORK_DIR/files/slurm/slurmdbd.conf" /etc/slurm/slurmdbd.conf
    chmod 600 /etc/slurm/slurmdbd.conf
    chown slurm:slurm /etc/slurm/slurmdbd.conf
fi

# Also publish slurm.conf to shared marketplace
if [ -d "$SLURM_BUILD_DIR" ] && [ -f /etc/slurm/slurm.conf ]; then
    cp /etc/slurm/slurm.conf "$SLURM_BUILD_DIR/slurm.conf"
    chmod 644 "$SLURM_BUILD_DIR/slurm.conf"
fi

# 5. Deploy systemd units & resilient munge drop-in
if [ -f "$WORK_DIR/files/slurm/slurmdbd.service" ]; then
    cp "$WORK_DIR/files/slurm/slurmdbd.service" /etc/systemd/system/
fi
if [ -f "$WORK_DIR/files/slurm/slurmctld.service" ]; then
    cp "$WORK_DIR/files/slurm/slurmctld.service" /etc/systemd/system/
fi
mkdir -p /etc/systemd/system/munge.service.d
cat << 'EOF' > /etc/systemd/system/munge.service.d/override.conf
[Unit]
After=network-online.target time-sync.target
StartLimitIntervalSec=0

[Service]
Restart=on-failure
RestartSec=5
EOF
chmod 0644 /etc/systemd/system/munge.service.d/override.conf

# 6. Firewall Configuration (UFW)
if command -v ufw &>/dev/null; then
    ufw allow 6817/tcp comment "SLURM slurmctld" || true
    ufw allow 6818/tcp comment "SLURM slurmd" || true
    ufw allow 6819/tcp comment "SLURM slurmdbd" || true
fi

# 7. Deploy administrative tools via 06_setup_tools.sh
if [ -x "$SCRIPT_DIR/06_setup_tools.sh" ]; then
    "$SCRIPT_DIR/06_setup_tools.sh"
fi

# 8. Start services if not running in container
if [ ! -f /.dockerenv ]; then
    systemctl daemon-reload || true
    systemctl enable slurmdbd || true
    systemctl restart slurmdbd || true
    systemctl enable slurmctld || true
    systemctl restart slurmctld || true

    # Initialize cluster accounting if needed
    sleep 2
    sacctmgr -i add cluster "$SLURM_CLUSTER_NAME" 2>/dev/null || true
    sacctmgr -i add account compute-account description="Compute accounts" Organization=lps 2>/dev/null || true
fi

# 9. Install sjstat utility
if [ -f "$SLURM_SRC_DIR/contribs/sjstat" ]; then
    cp "$SLURM_SRC_DIR/contribs/sjstat" /usr/bin/sjstat
    chmod +x /usr/bin/sjstat
elif [ -f "$SLURM_BUILD_DIR/sjstat" ]; then
    cp "$SLURM_BUILD_DIR/sjstat" /usr/bin/sjstat
    chmod +x /usr/bin/sjstat
fi

# 10. Install welcome MOTD banner
if [ -f "$WORK_DIR/files/00-main-message" ]; then
    echo "📋 Deploying welcome MOTD banner to /etc/update-motd.d/00-main-message..."
    mkdir -p /etc/update-motd.d
    cp "$WORK_DIR/files/00-main-message" /etc/update-motd.d/00-main-message
    chmod +x /etc/update-motd.d/00-main-message
fi

echo "✅ SLURM Master Daemons (slurmctld & slurmdbd) configured successfully!"
