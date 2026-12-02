#!/bin/bash
# ==============================================================================
# LPS / UFRJ - 06_setup_tools.sh
# Debian 13 (Trixie) - Deploy / Update SLURM Controller CLI Tools
# Installs all tools from files/tools/ to /usr/local/sbin (mode 0755, root:root)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
TOOLS_SRC_DIR="$WORK_DIR/files/tools"
TOOLS_DST_DIR="/usr/local/sbin"

echo "=============================================================================="
echo "🛠️  [Step 6/6] Installing / Updating SLURM Controller Administrative Tools"
echo "   Source Directory : $TOOLS_SRC_DIR"
echo "   Target Directory : $TOOLS_DST_DIR"
echo "=============================================================================="

if [ "$(id -u)" -ne 0 ]; then
    echo "❌ Error: This script must be run as root (or via sudo)." >&2
    exit 1
fi

if [ ! -d "$TOOLS_SRC_DIR" ]; then
    echo "❌ Error: Tools source directory not found: $TOOLS_SRC_DIR" >&2
    exit 1
fi

# Ensure Debian-packaged Python CLI dependencies (python3-typer, python3-rich)
if ! python3 -c "import typer, rich" >/dev/null 2>&1; then
    echo "📦 Installing python3-typer and python3-rich via apt..."
    apt-get update -y && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends python3-typer python3-rich
fi

mkdir -p "$TOOLS_DST_DIR"

# Remove deprecated fragmented scripts superseded by unified slurm-ctl
for legacy in slurm-reserve slurm-sync-config undrain-node; do
    if [ -f "$TOOLS_DST_DIR/$legacy" ]; then
        rm -f "$TOOLS_DST_DIR/$legacy"
        echo "   - Removed legacy tool: $TOOLS_DST_DIR/$legacy (replaced by slurm-ctl)"
    fi
done

INSTALLED_COUNT=0
for tool_path in "$TOOLS_SRC_DIR"/*; do
    [ -f "$tool_path" ] || continue
    tool_name="$(basename "$tool_path")"
    case "$tool_name" in
        .*|README*|*.md)
            continue
            ;;
    esac

    install -o root -g root -m 0755 "$tool_path" "$TOOLS_DST_DIR/$tool_name"
    echo "   + Installed: $TOOLS_DST_DIR/$tool_name (root:root 0755)"
    INSTALLED_COUNT=$((INSTALLED_COUNT + 1))
done

echo "✅ Successfully deployed $INSTALLED_COUNT tool(s) to $TOOLS_DST_DIR!"
