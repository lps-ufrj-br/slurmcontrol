# ==============================================================================
# LPS / UFRJ - Makefile for SLURM Controller (Master Node) (Debian 13)
# ==============================================================================
.DEFAULT_GOAL := help

SHELL := /bin/bash
SCRIPTS_DIR := scripts
TESTS_DIR := tests
CONFIG_ENV := config.env

# ANSI Color Codes
C_RESET  := \033[0m
C_BOLD   := \033[1m
C_RED    := \033[31m
C_GREEN  := \033[32m
C_YELLOW := \033[33m
C_BLUE   := \033[34m
C_PURPLE := \033[35m
C_CYAN   := \033[36m
C_WHITE  := \033[37m

# Variables from config.env (with fallbacks)
DEFAULT_HOSTNAME ?= $(shell awk -F'=' '/NODE_HOSTNAME=/ {gsub(/["$${}]/, ""); split($$2, a, ":-"); print (length(a)>1 ? a[2] : a[1])}' $(CONFIG_ENV) 2>/dev/null || echo "slurm-server")
DEFAULT_IP       ?= $(shell awk -F'=' '/NODE_IP=/ {gsub(/["$${}]/, ""); split($$2, a, ":-"); print (length(a)>1 ? a[2] : a[1])}' $(CONFIG_ENV) 2>/dev/null || echo "146.164.147.4")
DEFAULT_GATEWAY  ?= $(shell awk -F'=' '/GATEWAY=/ {gsub(/["$${}]/, ""); split($$2, a, ":-"); print (length(a)>1 ? a[2] : a[1])}' $(CONFIG_ENV) 2>/dev/null || echo "146.164.147.1")
DEFAULT_NETMASK  ?= $(shell awk -F'=' '/NETMASK=/ {gsub(/["$${}]/, ""); split($$2, a, ":-"); print (length(a)>1 ? a[2] : a[1])}' $(CONFIG_ENV) 2>/dev/null || echo "24")

NODE_HOSTNAME ?= $(DEFAULT_HOSTNAME)
NODE_IP       ?= $(DEFAULT_IP)
GATEWAY       ?= $(DEFAULT_GATEWAY)
NETMASK       ?= $(DEFAULT_NETMASK)

.PHONY: help
help: ## Display this help menu with instructions and available targets
	@echo "=============================================================================="
	@echo "🛠️  LPS SLURM Controller (Master Node) - Debian 13 Installation & Setup"
	@echo "=============================================================================="
	@echo "🚀 Main Operations:"
	@printf "  $(C_CYAN)%-20s$(C_RESET) %s\n" "install" "Interactive automated installation (steps 1 through 6)"
	@printf "  $(C_CYAN)%-20s$(C_RESET) %s\n" "update" "Safe production update: systemd units, munge drop-in & CLI tools"
	@printf "  $(C_CYAN)%-20s$(C_RESET) %s\n" "setup-tools" "Install/update all CLI tools from files/tools/ to /usr/local/sbin"
	@printf "  $(C_CYAN)%-20s$(C_RESET) %s\n" "reboot" "Reboot machine to apply kernel and system service updates"
	@echo ""
	@echo "📋 Step-by-Step Installation:"
	@printf "  $(C_GREEN)%-20s$(C_RESET) %s\n" "[Step 1] network" "Configure static network, hostname, and NOPASSWD sudo"
	@printf "  $(C_GREEN)%-20s$(C_RESET) %s\n" "[Step 2] base" "Install base packages, NFS market_place & LDAP NSS"
	@printf "  $(C_GREEN)%-20s$(C_RESET) %s\n" "[Step 3] db" "Install MariaDB & configure slurm_acct_db database"
	@printf "  $(C_GREEN)%-20s$(C_RESET) %s\n" "[Step 4] master" "Install munge master, slurmctld, slurmdbd & sync to marketplace"
	@printf "  $(C_GREEN)%-20s$(C_RESET) %s\n" "[Step 5] docker" "Install Docker CE & container runtime"
	@printf "  $(C_GREEN)%-20s$(C_RESET) %s\n" "[Step 6] setup-tools" "Deploy/update unified slurm-ctl CLI tool to /usr/local/sbin"
	@echo ""
	@echo "🔧 Cluster Operations & Utilities:"
	@printf "  $(C_BLUE)%-20s$(C_RESET) %s\n" "resolv" "Write persistent static /etc/resolv.conf without touching IP/hostname"
	@printf "  $(C_BLUE)%-20s$(C_RESET) %s\n" "reconfig" "Publish slurm.conf to marketplace & live-reload via slurm-ctl"
	@printf "  $(C_BLUE)%-20s$(C_RESET) %s\n" "build-slurm" "Compile SLURM source & generate .deb package in marketplace"
	@printf "  $(C_BLUE)%-20s$(C_RESET) %s\n" "undrain" "Resume drained/down nodes (e.g. make undrain NODES=caloba15)"
	@printf "  $(C_BLUE)%-20s$(C_RESET) %s\n" "reserve" "List active SLURM reservations via slurm-ctl"
	@printf "  $(C_BLUE)%-20s$(C_RESET) %s\n" "status" "Display active cluster partitions and running daemons"
	@echo ""
	@echo "🧪 Docker Validation (Debian 13 amd64):"
	@printf "  $(C_PURPLE)%-20s$(C_RESET) %s\n" "test-all" "Run automated validation matrix across all steps in Debian 13"
	@printf "  $(C_PURPLE)%-20s$(C_RESET) %s\n" "test-step" "Validate a single step in Debian 13 (e.g. make test-step STEP=03)"
	@printf "  $(C_PURPLE)%-20s$(C_RESET) %s\n" "test-shell" "Launch interactive test shell in clean Debian 13 container"
	@echo "=============================================================================="

.PHONY: check-root
check-root:
	@if [ "$$(id -u)" -ne 0 ]; then \
		echo -e "$(C_RED)❌ Error: This target must be executed as root (or via sudo).$(C_RESET)"; \
		exit 1; \
	fi

.PHONY: install
install: check-root ## Run the complete setup sequentially (Steps 1 to 5)
	@echo "=============================================================================="
	@echo "🚀 Starting Full SLURM Controller Setup (Debian 13)"
	@echo "=============================================================================="
	@read -p "[?] Enter Node Hostname [$(DEFAULT_HOSTNAME)]: " in_host; \
	HOST_TO_USE=$${in_host:-$(DEFAULT_HOSTNAME)}; \
	read -p "[?] Enter Node IP Address [$(DEFAULT_IP)]: " in_ip; \
	IP_TO_USE=$${in_ip:-$(DEFAULT_IP)}; \
	read -p "[?] Enter Gateway IP [$(DEFAULT_GATEWAY)]: " in_gw; \
	GW_TO_USE=$${in_gw:-$(DEFAULT_GATEWAY)}; \
	read -p "[?] Enter Subnet Netmask CIDR [$(DEFAULT_NETMASK)]: " in_mask; \
	MASK_TO_USE=$${in_mask:-$(DEFAULT_NETMASK)}; \
	echo ""; \
	echo "------------------------------------------------------------------------------"; \
	echo "📋 Configuration Summary:"; \
	echo "   Hostname     : $$HOST_TO_USE"; \
	echo "   IP / Netmask : $$IP_TO_USE/$$MASK_TO_USE"; \
	echo "   Gateway      : $$GW_TO_USE"; \
	echo "------------------------------------------------------------------------------"; \
	echo ""; \
	NODE_IP="$$IP_TO_USE" NODE_HOSTNAME="$$HOST_TO_USE" GATEWAY="$$GW_TO_USE" NETMASK="$$MASK_TO_USE" \
		./$(SCRIPTS_DIR)/01_setup_network.sh "$$IP_TO_USE" "$$HOST_TO_USE"
	@./$(SCRIPTS_DIR)/02_install_base.sh
	@./$(SCRIPTS_DIR)/03_install_database.sh
	@./$(SCRIPTS_DIR)/04_install_slurm_master.sh
	@./$(SCRIPTS_DIR)/05_install_docker.sh
	@./$(SCRIPTS_DIR)/06_setup_tools.sh
	@echo ""
	@echo "=============================================================================="
	@echo "🎉 SLURM Controller installation complete! Please reboot (sudo make reboot)."
	@echo "=============================================================================="

.PHONY: network
network: check-root ## [Step 1] Configure static networking and hostname
	@read -p "[?] Enter Node Hostname [$(DEFAULT_HOSTNAME)]: " in_host; \
	HOST_TO_USE=$${in_host:-$(DEFAULT_HOSTNAME)}; \
	read -p "[?] Enter Node IP Address [$(DEFAULT_IP)]: " in_ip; \
	IP_TO_USE=$${in_ip:-$(DEFAULT_IP)}; \
	./$(SCRIPTS_DIR)/01_setup_network.sh "$$IP_TO_USE" "$$HOST_TO_USE"

.PHONY: base
base: check-root ## [Step 2] Install base utilities, NFS market_place & LDAP NSS
	@./$(SCRIPTS_DIR)/02_install_base.sh

.PHONY: db
db: check-root ## [Step 3] Install MariaDB & slurm_acct_db database
	@./$(SCRIPTS_DIR)/03_install_database.sh

.PHONY: master
master: check-root ## [Step 4] Install munge master, slurmctld & slurmdbd
	@./$(SCRIPTS_DIR)/04_install_slurm_master.sh

.PHONY: docker
docker: check-root ## [Step 5] Install Docker CE & container runtime
	@./$(SCRIPTS_DIR)/05_install_docker.sh

# ------------------------------------------------------------------------------
# Cluster Operations:
# ------------------------------------------------------------------------------
.PHONY: update setup-tools resolv reconfig undrain reserve status build-slurm reboot
update: check-root ## Safe production update (systemd units, munge drop-in & CLI tools)
	@bash ./$(SCRIPTS_DIR)/update_services.sh

setup-tools: check-root ## [Step 6] Deploy/update all CLI tools from files/tools/ to /usr/local/sbin
	@./$(SCRIPTS_DIR)/06_setup_tools.sh

resolv: check-root ## Write persistent static /etc/resolv.conf without touching IP/hostname
	@systemctl stop systemd-resolved systemd-networkd NetworkManager dhcpcd 2>/dev/null || true
	@systemctl disable systemd-resolved systemd-networkd NetworkManager dhcpcd 2>/dev/null || true
	@if [ -f /etc/dhcpcd.conf ] && ! grep -q "^nohook resolv.conf" /etc/dhcpcd.conf; then echo "nohook resolv.conf" >> /etc/dhcpcd.conf; fi
	@chattr -i /etc/resolv.conf 2>/dev/null || true
	@[ -L /etc/resolv.conf ] && rm -f /etc/resolv.conf || true
	@printf "search lps.ufrj.br\nnameserver 146.164.147.2\nnameserver 8.8.8.8\nnameserver 1.1.1.1\n" > /etc/resolv.conf
	@chmod 0644 /etc/resolv.conf
	@chattr +i /etc/resolv.conf 2>/dev/null || true
	@echo "✅ Persistent /etc/resolv.conf configured and locked (chattr +i)."

build-slurm: check-root ## Build and package SLURM .deb into marketplace (e.g. make build-slurm VERSION=24.11.1)
	@./$(SCRIPTS_DIR)/build_slurm_deb.sh $(or $(VERSION),$(DEFAULT_VERSION))

reconfig: check-root ## Validate slurm.conf, publish to marketplace & reload live
	@if [ -x /usr/local/sbin/slurm-ctl ]; then \
		/usr/local/sbin/slurm-ctl sync-config $(if $(wildcard files/slurm/slurm.conf),files/slurm/slurm.conf,); \
	else \
		python3 files/tools/slurm-ctl sync-config $(if $(wildcard files/slurm/slurm.conf),files/slurm/slurm.conf,); \
	fi

undrain: check-root ## Resume drained/down node(s) (e.g. make undrain NODES=caloba15)
	@if [ -z "$(NODES)" ]; then \
		echo "Usage: sudo make undrain NODES=<nodename>"; \
		exit 1; \
	fi
	@if [ -x /usr/local/sbin/slurm-ctl ]; then \
		/usr/local/sbin/slurm-ctl undrain $(NODES); \
	else \
		python3 files/tools/slurm-ctl undrain $(NODES); \
	fi

reserve: check-root ## List active SLURM reservations via slurm-ctl
	@if [ -x /usr/local/sbin/slurm-ctl ]; then \
		/usr/local/sbin/slurm-ctl reserve list; \
	else \
		python3 files/tools/slurm-ctl reserve list; \
	fi

status: ## Check SLURM daemon status and partition overview
	@if [ -x /usr/local/sbin/slurm-ctl ]; then \
		/usr/local/sbin/slurm-ctl status; \
	else \
		python3 files/tools/slurm-ctl status; \
	fi

reboot: check-root ## Reboot the node to apply updates
	@echo "🔄 Rebooting machine..."
	@reboot

# ------------------------------------------------------------------------------
# Docker Validation Targets (Debian 13 amd64)
# ------------------------------------------------------------------------------
.PHONY: test-shell test-step test-all
test-shell: ## Launch interactive test shell in clean Debian 13 container
	@./$(TESTS_DIR)/test_in_docker.sh shell

test-step: ## Validate a single step in Debian 13 container (e.g. make test-step STEP=03)
	@./$(TESTS_DIR)/test_in_docker.sh $(or $(STEP),all)

test-all: ## Run the full validation matrix in a Debian 13 container
	@./$(TESTS_DIR)/test_in_docker.sh all
