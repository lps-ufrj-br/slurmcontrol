#!/usr/bin/env bash
# ==============================================================================
# LPS / UFRJ - slurmcontrol/scripts/update_services.sh
# Safe production update: deploys resilient systemd units (slurmdbd, slurmctld,
# munge drop-in) and updates CLI tools WITHOUT touching MariaDB, munge.key,
# /etc/slurm/slurm.conf, or network configuration.
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="$(dirname "$SCRIPT_DIR")"

if [[ $EUID -ne 0 ]]; then
    echo "❌ Error: This script must be executed as root (or via sudo)." >&2
    exit 1
fi

echo "=============================================================================="
echo "🔄 Updating SLURM Controller systemd units & CLI tools (Production-Safe)"
echo "=============================================================================="

# 1. Optional git pull (skipped when invoked by `play tools update`)
if [[ "${SKIP_GIT_PULL:-0}" != "1" ]] && [[ -d "$WORK_DIR/.git" ]]; then
    echo "📥 Pulling latest changes from origin..."
    git -C "$WORK_DIR" pull --ff-only || true
fi

# 2. Deploy resilient systemd units for slurmdbd & slurmctld
if [[ -f "$WORK_DIR/files/slurm/slurmdbd.service" ]]; then
    install -m 0644 "$WORK_DIR/files/slurm/slurmdbd.service" /etc/systemd/system/slurmdbd.service
    echo "   + Updated /etc/systemd/system/slurmdbd.service"
fi

if [[ -f "$WORK_DIR/files/slurm/slurmctld.service" ]]; then
    install -m 0644 "$WORK_DIR/files/slurm/slurmctld.service" /etc/systemd/system/slurmctld.service
    echo "   + Updated /etc/systemd/system/slurmctld.service"
fi

# 3. Deploy resilient systemd drop-in for munge.service (auto-recover after power outage)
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
echo "   + Updated /etc/systemd/system/munge.service.d/override.conf"

# 4. Refresh CLI tools (slurm-ctl)
if [[ -f "$SCRIPT_DIR/06_setup_tools.sh" ]]; then
    bash "$SCRIPT_DIR/06_setup_tools.sh"
fi

# 5. Reload systemd and ensure daemons are enabled & running (safe: slurmctld restart keeps jobs alive)
if [[ ! -f /.dockerenv ]]; then
    systemctl daemon-reload
    systemctl enable munge slurmdbd slurmctld 2>/dev/null || true
    if ! systemctl is-active --quiet munge; then
        systemctl start munge
    fi
    systemctl restart slurmdbd
    systemctl restart slurmctld
    echo "✅ systemd reloaded and munge/slurmdbd/slurmctld verified active!"
else
    echo "ℹ️  Container environment detected; skipped systemctl reload/restart."
fi
