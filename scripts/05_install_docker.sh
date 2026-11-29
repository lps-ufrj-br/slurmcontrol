#!/usr/bin/env bash
# ==============================================================================
# LPS / UFRJ - 05_install_docker.sh
# Debian 13 (Trixie) - Docker CE & Maintenance Automation for SLURM Controller
# Target Host: slurm-server.lps.ufrj.br
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

if [ -f "$WORK_DIR/config.env" ]; then
    # shellcheck disable=SC1091
    source "$WORK_DIR/config.env"
fi

ADMIN_USER="${ADMIN_USER:-cluster}"

echo "=============================================================================="
echo "🐳 [Step 5/5] Installing Docker CE & Cleanup Automation (Debian 13)"
echo "=============================================================================="

export DEBIAN_FRONTEND=noninteractive

# 1. Official Docker Apt Keyring & Repository
echo "📦 Setting up Docker official repository..."
apt-get update -y
apt-get install -y ca-certificates curl gnupg

install -m 0755 -d /etc/apt/keyrings
if [ ! -f /etc/apt/keyrings/docker.asc ]; then
    curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
    chmod a+r /etc/apt/keyrings/docker.asc
fi

# Detect Debian codename (fallback to bookworm if trixie repo is still settling)
DEBIAN_CODENAME=$(grep -oP 'VERSION_CODENAME=\K\w+' /etc/os-release 2>/dev/null || echo "trixie")
if [ "$DEBIAN_CODENAME" = "trixie" ]; then
    REPO_SUITE="bookworm"
else
    REPO_SUITE="$DEBIAN_CODENAME"
fi

cat <<EOF > /etc/apt/sources.list.d/docker.sources
Types: deb
URIs: https://download.docker.com/linux/debian
Suites: $REPO_SUITE
Components: stable
Signed-By: /etc/apt/keyrings/docker.asc
EOF

apt-get update -y
apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

# 2. Configure Daemon (Log Rotation 50m)
echo "⚙️ Configuring Docker daemon logging limits..."
mkdir -p /etc/docker
cat <<EOF > /etc/docker/daemon.json
{
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "50m",
    "max-file": "3"
  }
}
EOF

# 3. Add admin user to docker group
groupadd -f docker
if id "$ADMIN_USER" &>/dev/null; then
    usermod -aG docker "$ADMIN_USER"
    echo "👤 Added $ADMIN_USER to docker group."
fi

# 4. Enable and start Docker service
if [ ! -f /.dockerenv ]; then
    systemctl daemon-reload || true
    systemctl enable docker || true
    systemctl restart docker || true
fi

echo "✅ Docker CE configured successfully!"
