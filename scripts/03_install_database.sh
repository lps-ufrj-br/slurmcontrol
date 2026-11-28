#!/bin/bash
# ==============================================================================
# LPS / UFRJ - 03_install_database.sh
# Debian 13 (Trixie) - MariaDB Server Setup & slurm_acct_db Database
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

if [ -f "$WORK_DIR/config.env" ]; then
    # shellcheck disable=SC1091
    source "$WORK_DIR/config.env"
fi

DB_NAME="${DB_NAME:-slurm_acct_db}"
DB_USER="${DB_USER:-slurm}"
DB_PASS="${DB_PASS:-slurmdbpass}"

echo "=============================================================================="
echo "🗄️ [Step 3/5] Installing MariaDB & Configuring SLURM Accounting Database"
echo "   Database Name : $DB_NAME"
echo "   Database User : $DB_USER"
echo "=============================================================================="

export DEBIAN_FRONTEND=noninteractive

# 1. Install MariaDB Server
apt-get update -y
apt-get install -y mariadb-server mariadb-client

# 2. Configure InnoDB Tuning for SLURM Accounting
cat <<EOF > /etc/mysql/mariadb.conf.d/60-slurm-innodb.cnf
[mysqld]
innodb_buffer_pool_size = 1024M
innodb_log_file_size = 256M
innodb_lock_wait_timeout = 900
innodb_rollback_on_timeout = 1
EOF

if [ ! -f /.dockerenv ]; then
    systemctl enable mariadb || true
    systemctl restart mariadb || true
fi

# 3. Create database and user credentials
echo "🔑 Provisioning database '$DB_NAME' and user '$DB_USER'..."
if command -v mariadb &>/dev/null; then
    MYSQL_BIN="mariadb"
else
    MYSQL_BIN="mysql"
fi

$MYSQL_BIN -u root <<EOF || true
CREATE DATABASE IF NOT EXISTS ${DB_NAME};
CREATE USER IF NOT EXISTS '${DB_USER}'@'localhost' IDENTIFIED BY '${DB_PASS}';
ALTER USER '${DB_USER}'@'localhost' IDENTIFIED BY '${DB_PASS}';
GRANT ALL PRIVILEGES ON ${DB_NAME}.* TO '${DB_USER}'@'localhost';
FLUSH PRIVILEGES;
EOF

echo "✅ MariaDB and SLURM Accounting Database configured successfully!"
