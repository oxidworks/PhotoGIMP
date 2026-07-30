#!/bin/bash
# PhotoGIMP installer for Linux
# Detects the installed GIMP version and copies config files accordingly.

set -eu

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CONFIG_SRC="$SCRIPT_DIR/.config/GIMP/3.0"

PHOTOGIMP_HOME="${XDG_DATA_HOME:-$HOME/.local/share}/photogimp"
LAUNCHER="$PHOTOGIMP_HOME/photogimp-launch"

# GIMP detection lives in photogimp-launch, which needs it at every launch.
# Sourcing it here keeps the installer and the launcher from ever disagreeing
# about which GIMP, and which config directory, is in play.
PHOTOGIMP_SOURCE_ONLY=1
# shellcheck source=photogimp-launch
. "$SCRIPT_DIR/photogimp-launch"

# --- Main ---

echo "PhotoGIMP Installer"
echo "==================="

GIMP_CONFIG=$(detect_gimp_config_dir)
echo "GIMP config directory: $GIMP_CONFIG"

# GIMP has never run for this version, so the directory does not exist yet.
# Let GIMP create it -- that also runs GIMP's own migration from the previous
# version, which is what carries the user's brushes and plug-ins across.
if [ ! -d "$GIMP_CONFIG" ]; then
    echo "Config directory does not exist yet; asking GIMP to create it..."
    bootstrap_config_dir "$(detect_gimp_flavor)"
fi

if [ ! -d "$GIMP_CONFIG" ]; then
    echo ""
    echo "Could not create the config directory."
    echo "Please start GIMP once, close it, then run this script again."
    exit 1
fi

# Backup existing config
BACKUP="$GIMP_CONFIG.backup-$(date +%Y%m%d-%H%M%S)"
echo "Backing up current config to: $BACKUP"
cp -a "$GIMP_CONFIG" "$BACKUP"

# Copy PhotoGIMP config files
echo "Installing PhotoGIMP config..."
cp -a "$CONFIG_SRC"/. "$GIMP_CONFIG"/

# Keep a copy of the payload and the launcher outside the extracted download,
# which the user is free to delete. The launcher restores from this copy after
# a GIMP update.
echo "Installing launcher..."
mkdir -p "$PHOTOGIMP_HOME"
rm -rf "$PHOTOGIMP_HOME/payload"
mkdir -p "$PHOTOGIMP_HOME/payload"
cp -a "$CONFIG_SRC"/. "$PHOTOGIMP_HOME/payload"/
cp -a "$SCRIPT_DIR/photogimp-launch" "$LAUNCHER"
chmod 0755 "$LAUNCHER"

# Install desktop file
DESKTOP_SRC="$SCRIPT_DIR/.local/share/applications/org.gimp.GIMP.desktop"
DESKTOP_DST="$HOME/.local/share/applications/org.gimp.GIMP.desktop"

if [ -f "$DESKTOP_SRC" ]; then
    mkdir -p "$(dirname "$DESKTOP_DST")"
    # Exec points at the launcher so PhotoGIMP is re-applied after a GIMP
    # update. Same filename as GIMP's own entry, so this shadows it, which
    # means "Open with GIMP" from a file manager goes through it too.
    #
    # GIMP's window class is plain "gimp" -- it is not version-suffixed, on 3.0
    # or 3.2. GIMP's own desktop entry ships StartupWMClass=gimp; check with
    # `xprop WM_CLASS` on a GIMP window. Deriving "gimp-3.2" from the version
    # leaves taskbar grouping just as broken as "gimp-3.0" did.
    sed -e "s|^Exec=.*|Exec=$LAUNCHER %U|" \
        -e 's|^StartupWMClass=.*|StartupWMClass=gimp|' \
        "$DESKTOP_SRC" > "$DESKTOP_DST"
    echo "Desktop file installed."
fi

# Install icons
if [ -d "$SCRIPT_DIR/.local/share/icons" ]; then
    mkdir -p "$HOME/.local/share/icons"
    cp -a "$SCRIPT_DIR/.local/share/icons"/. "$HOME/.local/share/icons"/
    echo "Icons installed."
fi

echo ""
echo "Done! Start PhotoGIMP from your applications menu."
echo "PhotoGIMP re-applies itself after a GIMP update; there is nothing to re-run."
echo "To restore your previous settings: cp -a '$BACKUP'/. '$GIMP_CONFIG'/"
