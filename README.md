# SLURM Controller - Master Node (Debian 13 Trixie)

[![Debian 13](https://img.shields.io/badge/Debian-13%20Trixie-A81D33?style=flat&logo=debian&logoColor=white)](https://www.debian.org/)
[![Slurm](https://img.shields.io/badge/Slurm-slurmctld%20master-00599C?style=flat)](https://slurm.schedmd.com/)
[![MariaDB](https://img.shields.io/badge/Database-MariaDB%20Accounting-C0765A?style=flat&logo=mariadb&logoColor=white)](https://mariadb.org/)
[![Munge](https://img.shields.io/badge/Auth-Munge%20Master-blue?style=flat)](https://github.com/dun/munge)

This directory contains modular scripts and an orchestrating **Makefile** for installing, provisioning, and maintaining the **SLURM Master Controller (`slurmctld`) and Accounting Database (`slurmdbd`)** on **Debian 13 (Trixie)** (`146.164.147.4`).

The SLURM Controller acts as the brain of the Caloba HPC cluster at LPS/UFRJ. It is responsible for workload scheduling across CPU and GPU partitions, resource accounting, job state tracking, munge key generation, and cluster configuration synchronization.

---

## 📁 Repository Structure

```text
slurmcontrol/
├── Makefile                        # Master orchestration targets with interactive prompts
├── README.md                       # Comprehensive documentation and manual guide
├── PROPOSTA.md                     # Technical specification and tasks
├── config.env                      # Local node and cluster environment variables
├── .gitignore                      # Git ignored patterns
├── scripts/
│   ├── 01_setup_network.sh         # Static network 146.164.147.4, hostname & sudoers
│   ├── 02_install_base.sh          # Sysctl, resilient NFS market_place & LDAP NSS
│   ├── 03_install_database.sh      # MariaDB server, InnoDB tuning & slurm_acct_db setup
│   ├── 04_install_slurm_master.sh  # Munge master, slurmctld, slurmdbd & sync to marketplace
│   ├── 05_install_docker.sh        # Docker CE, compose plugin & maintenance automation
│   └── build_slurm_deb.sh          # Official SLURM compiler & Debian package generator (fpm)
├── files/
│   ├── 00-main-message             # MOTD login banner for the SLURM Controller
│   ├── tools/
│   │   ├── undrain-node            # Admin CLI to resume DRAIN/DOWN nodes
│   │   ├── slurm-reserve           # Admin CLI to manage compute reservations
│   │   └── slurm-sync-config       # CLI to validate, publish & live-reload slurm.conf
│   ├── slurm/
│   │   ├── slurm.conf              # Master cluster configuration file
│   │   ├── slurmdbd.conf           # Accounting daemon database configuration
│   │   ├── slurmctld.service       # Systemd unit for the central controller
│   │   └── slurmdbd.service        # Systemd unit for the database daemon
│   ├── 60-lps-sshd.conf            # SSH server drop-in
│   ├── timesyncd.conf              # NTP configuration (crucial for slurmctld)
│   └── nslcd.conf                  # LDAP NSS client template
└── tests/
    └── test_in_docker.sh           # Automated Docker validation in Debian 13 (Trixie)
```

---

## 🛠️ Makefile Commands

You can run the full automated setup or execute individual phases:

```bash
# Display help and all available targets
make help

# Run complete interactive installation (steps 1 through 5)
sudo make install

# Or execute specific steps individually:
sudo make network           # [Step 1] Configure static networking and hostname (interactive)
sudo make base              # [Step 2] Install base utilities, NFS market_place & LDAP NSS
sudo make db                # [Step 3] Install MariaDB & slurm_acct_db database
sudo make master            # [Step 4] Install munge master, slurmctld & slurmdbd
sudo make docker            # [Step 5] Install Docker CE & maintenance automation

# 🔧 Cluster Management Utilities:
sudo make reconfig          # Validate slurm.conf, publish to marketplace & live reload cluster
sudo make build-slurm       # Compile SLURM source & generate .deb package in marketplace
sudo make undrain NODES=... # Resume drained/down node(s) (e.g. NODES=caloba15)
sudo make reserve           # Manage compute node reservations
make status                 # Display partition states and active daemons
sudo make reboot            # Reboot the machine to apply kernel/service updates

# 🧪 Docker Validation (Debian 13 amd64 container simulation)
make test-all               # Run validation matrix across all steps in Debian 13
make test-step STEP=04      # Validate specific step (e.g. step 4 SLURM master setup)
make test-shell             # Open interactive shell inside Debian 13 container
```

---

## ⚙️ Configuration (`config.env`)

The [`config.env`](config.env) file sets default parameters for the controller:

```bash
NODE_HOSTNAME="slurm-server"
NODE_IP="146.164.147.4"
NETMASK="24"
GATEWAY="146.164.147.1"
DOMAIN="lps.ufrj.br"
ADMIN_USER="cluster"
DB_NAME="slurm_acct_db"
DB_USER="slurm"
SLURM_CLUSTER_NAME="caloba"
SLURM_BUILD_DIR="/mnt/market_place/slurm_build"
SLURM_VERSION="24.11.1"
```

> **Tip:** When executing `sudo make install` or `sudo make network`, you will be prompted for hostname, IP, gateway, etc., with these defaults pre-filled (press <kbd>Enter</kbd> to accept).

---

## 🔧 Administrative Cluster Tools (`files/tools/`)

All utilities are installed in `/usr/local/sbin/` and can be run directly from the terminal:

### 1. `undrain-node` (Resume Compute Workers):
Quickly bring nodes back to service after transient errors or reboots:
```bash
sudo undrain-node caloba15
sudo undrain-node "caloba[10-21]" --reason "Memory checks cleared"
```

### 2. `slurm-reserve` (Resource Reservations):
Reserve specific compute nodes for classes, thesis defenses, or dedicated benchmarks:
```bash
# Create a 4-hour GPU reservation:
sudo slurm-reserve create --name aula_deeplearning --nodes caloba[60-63] --users joao.pinto,aluno1 --duration 04:00:00

# List active reservations:
sudo slurm-reserve list

# Delete a reservation:
sudo slurm-reserve delete --name aula_deeplearning
```

### 3. `slurm-sync-config` (Zero-Downtime Cluster Reconfigure):
Validates `/etc/slurm/slurm.conf`, publishes it to `/mnt/market_place/slurm_build/slurm.conf` (where workers and login nodes read it), and executes `scontrol reconfigure`:
```bash
sudo slurm-sync-config
# Or via Makefile:
sudo make reconfig
```

---

## 📖 Manual Step-by-Step Installation Guide

For administrators performing the installation manually, this section documents each step in detail:

### Step 1: Network & Administrative Privileges
- Detects the active physical Ethernet interface.
- Applies static IP (`146.164.147.4/24`), gateway (`146.164.147.1`), and search domain (`lps.ufrj.br`) in `/etc/network/interfaces`.
- Configures `cluster ALL=(ALL:ALL) NOPASSWD: ALL` in `/etc/sudoers.d/cluster`.

### Step 2: System Hardening, NFS market_place & LDAP NSS
- Kernel OOM reboot constraints (`vm.panic_on_oom=1`, `kernel.panic=10`).
- Mounts `/mnt/market_place` using `_netdev,nofail,bg,intr` (dedicated for Slurm build, config, and munge keys).
- Debconf preseeding for silent installation of `libnss-ldapd` and `nslcd` (resolves LDAP users/groups for Slurm without Kerberos or `/home` mounting).

### Step 3: Database & Accounting Backend (MariaDB)
- Installs `mariadb-server` and applies InnoDB performance tuning in `/etc/mysql/mariadb.conf.d/60-slurm-innodb.cnf`.
- Creates database `slurm_acct_db` and grants privileges to user `slurm@localhost`.

### Step 4: SLURM Master Daemons (`slurmctld` & `slurmdbd`)
- Generates master `munge.key` (mode `0400`, owner `munge:munge`) and publishes a copy to `/mnt/market_place/slurm_build/munge.key`.
- Installs SLURM controller packages (`slurmctld`, `slurmdbd`, `slurm-client`).
- Deploys `slurm.conf` and `slurmdbd.conf`, starts `slurmdbd` first, then starts `slurmctld`.
- Deploys cluster management tools (`undrain-node`, `slurm-reserve`, `slurm-sync-config`) into `/usr/local/sbin/`.
- Initializes default cluster and account in the accounting database (`sacctmgr add cluster caloba`).

### Step 5: Docker CE & Container Runtime
- Installs official Docker CE, CLI, and Docker Compose plugins for Debian.
- Configures `/etc/docker/daemon.json` with log rotation limits (`50m`, max 3 files).
- Adds the local cluster administrator (`cluster`) to the `docker` group.
- Enables and starts the Docker daemon without aggressive boot-time pruning.
