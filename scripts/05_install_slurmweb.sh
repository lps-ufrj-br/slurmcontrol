#!/bin/bash
# ==============================================================================
# LPS / UFRJ - 05_install_slurmweb.sh
# Debian 13 (Trixie) - Slurm-Web Dashboard & slurmrestd Service (Optional)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

echo "=============================================================================="
echo "🌐 [Step 5/5] Configuring Slurm-Web Dashboard & slurmrestd (Debian 13)"
echo "=============================================================================="

export DEBIAN_FRONTEND=noninteractive

# Install dependencies
apt-get update -y
apt-get install -y python3 python3-pip python3-venv libjson-c-dev libhttp-parser-dev

# Deploy Slurm-Web configuration files
mkdir -p /etc/slurm-web /etc/slurm-web/templates
if [ -d "$WORK_DIR/files/slurmweb" ]; then
    cp "$WORK_DIR/files/slurmweb/"*.ini /etc/slurm-web/ 2>/dev/null || true
    cp "$WORK_DIR/files/slurmweb/"*.yml /etc/slurm-web/ 2>/dev/null || true
    if [ -f "$WORK_DIR/files/slurmweb/slurmrestd.service" ]; then
        cp "$WORK_DIR/files/slurmweb/slurmrestd.service" /etc/systemd/system/
    fi
fi

if [ ! -f /.dockerenv ]; then
    systemctl daemon-reload || true
    systemctl enable slurmrestd || true
    systemctl restart slurmrestd || true
fi

echo "✅ Slurm-Web / slurmrestd configuration completed!"
