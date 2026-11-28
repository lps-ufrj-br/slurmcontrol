#!/bin/bash
# ==============================================================================
# LPS / UFRJ - build_slurm_deb.sh
# Debian 13 (Trixie) - Compiles SLURM and packages it into a .deb archive via fpm
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

if [ -f "$WORK_DIR/config.env" ]; then
    # shellcheck disable=SC1091
    source "$WORK_DIR/config.env"
fi

SLURM_BUILD_DIR="${SLURM_BUILD_DIR:-/mnt/market_place/slurm_build}"
TARGET_VERSION="${1:-${SLURM_VERSION:-24.11.1}}"
PKG_RELEASE="${2:-1.0}"
JOBS=$(nproc 2>/dev/null || echo 4)

echo "=============================================================================="
echo "🔨 LPS / UFRJ - SLURM Debian Package Builder"
echo "   Target Version   : $TARGET_VERSION"
echo "   Package Release  : $PKG_RELEASE"
echo "   Build Directory  : $SLURM_BUILD_DIR"
echo "   Parallel Jobs    : $JOBS"
echo "=============================================================================="

export DEBIAN_FRONTEND=noninteractive

# 1. Install compilation prerequisites
echo "📦 Installing build tools and dependencies..."
apt-get update -y
apt-get install -y \
    linux-headers-"$(uname -r 2>/dev/null || echo "amd64")" \
    build-essential gcc make \
    libdbus-1-dev libssl-dev libpam0g-dev libpam-dev \
    libmariadb-dev-compat libmariadb-dev \
    libhttp-parser-dev libjson-c-dev \
    bzip2 wget curl ruby ruby-dev rubygems

# 2. Ensure fpm packaging tool is available
if ! command -v fpm &>/dev/null; then
    echo "💎 Installing fpm via Ruby gems..."
    gem install --no-document fpm
fi

# 3. Prepare build workspace
mkdir -p "$SLURM_BUILD_DIR"
cd "$SLURM_BUILD_DIR"

TARBALL="slurm-${TARGET_VERSION}.tar.bz2"
TARBALL_URL="https://download.schedmd.com/slurm/${TARBALL}"

if [ ! -f "$TARBALL" ]; then
    echo "📥 Downloading SLURM source from $TARBALL_URL..."
    wget -q --show-progress "$TARBALL_URL"
fi

SRC_DIR="slurm-${TARGET_VERSION}"
if [ ! -d "$SRC_DIR" ]; then
    echo "📂 Extracting source tarball..."
    tar -xjf "$TARBALL"
fi

cd "$SRC_DIR"

# 4. Configure & Compile SLURM
STAGE_DIR="$SLURM_BUILD_DIR/build"
rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR"

echo "⚙️ Configuring SLURM with PAM, MySQL accounting, and system directories..."
./configure \
    --prefix="$STAGE_DIR" \
    --sysconfdir=/etc/slurm \
    --enable-pam \
    --with-pam_dir=/lib/x86_64-linux-gnu/security/ \
    --without-shared-libslurm

echo "🔨 Compiling SLURM ($JOBS cores)..."
make -j"$JOBS"

echo "💾 Staging installation into $STAGE_DIR..."
make install
make contrib

# 5. Build official .deb package with fpm
cd "$SLURM_BUILD_DIR"
PKG_NAME="slurm-${TARGET_VERSION}"
DEB_FILE="${PKG_NAME}_${PKG_RELEASE}_amd64.deb"

echo "📦 Generating Debian package ($DEB_FILE)..."
fpm -s dir -t deb \
    -v "$PKG_RELEASE" \
    -n "$PKG_NAME" \
    --prefix=/usr \
    -C "$STAGE_DIR" \
    --force \
    .

if [ -f "$DEB_FILE" ]; then
    echo -e "\n=============================================================================="
    echo "🎉 SUCCESS: SLURM package created successfully!"
    echo "   File: $SLURM_BUILD_DIR/$DEB_FILE"
    echo "==============================================================================\n"
else
    echo "❌ Error: Failed to generate $DEB_FILE" >&2
    exit 1
fi
