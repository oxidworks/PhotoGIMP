#!/bin/bash
# PhotoGIMP installer for Linux
# Detects the installed GIMP version and copies config files accordingly.

set -eu

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CONFIG_SRC="$SCRIPT_DIR/.config/GIMP/3.0"

# --- Detect GIMP ---

# Echoes "native" or "flatpak". Echoes nothing if GIMP was not found.
detect_gimp_flavor() {
    local cmd
    for cmd in gimp gimp-3 gimp-3.2 gimp-3.0; do
        if command -v "$cmd" >/dev/null; then
            echo "native"
            return 0
        fi
    done
    if command -v flatpak >/dev/null && flatpak info org.gimp.GIMP >/dev/null 2>&1; then
        echo "flatpak"
    fi
    return 0
}

# Echoes the installed GIMP version as major.minor, e.g. "3.2".
detect_gimp_version() {
    local flavor="$1" cmd version=""

    case "$flavor" in
        native)
            for cmd in gimp gimp-3 gimp-3.2 gimp-3.0; do
                command -v "$cmd" >/dev/null || continue
                version=$("$cmd" --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+' | head -1 || true)
                [ -n "$version" ] && break
            done
            ;;
        flatpak)
            # `flatpak info` answers in milliseconds. `flatpak run ... --version`
            # starts the whole sandbox, which takes seconds -- too slow to be
            # worth it here, and far too slow once this runs on every launch.
            version=$(flatpak info org.gimp.GIMP 2>/dev/null |
                sed -n 's/^[[:space:]]*Version:[[:space:]]*//p' | head -1 || true)
            version=$(echo "$version" | grep -oE '^[0-9]+\.[0-9]+' || true)
            ;;
    esac

    [ -n "$version" ] && echo "$version"
    return 0
}

# Echoes the highest-numbered GIMP config directory that already exists.
#
# Compares directory NAMES, not full paths. Sorting full paths on "." ranks
# them by the leading path components (which also contain dots), so
# ~/.config/GIMP/3.10 sorts below ~/.config/GIMP/3.2.
newest_existing_config_dir() {
    local base="$1" d name
    [ -d "$base" ] || return 0
    for d in "$base"/*/; do
        [ -d "$d" ] || continue
        name=${d%/}
        name=${name##*/}
        case "$name" in
            [0-9]*.[0-9]*) echo "$name" ;;
        esac
    done | sort -t. -k1,1n -k2,2n | tail -1
    return 0
}

# Echoes the config directory the installed GIMP will actually use.
#
# Note there is no Flatpak-specific path here. GIMP 3's Flatpak does NOT keep
# its configuration in ~/.var/app/org.gimp.GIMP/config: the manifest grants
# --filesystem=xdg-config/GIMP:create and GIMP reads the host directory. That
# directory does get created and stays empty, so testing it with -d and
# preferring it sends the whole install somewhere GIMP never reads.
#
# Confirm on any machine with:
#   flatpak run --command=gimp-console org.gimp.GIMP -i --verbose --quit | grep gimprc
detect_gimp_config_dir() {
    local config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
    local flavor version newest

    # Ask GIMP which version it is. This is the only answer that stays correct
    # right after an update, when the new config directory does not exist yet.
    flavor=$(detect_gimp_flavor)
    if [ -n "$flavor" ]; then
        version=$(detect_gimp_version "$flavor")
        if [ -n "$version" ]; then
            echo "$config_home/GIMP/$version"
            return 0
        fi
    fi

    # Fall back to whatever GIMP has already created.
    newest=$(newest_existing_config_dir "$config_home/GIMP")
    if [ -n "$newest" ]; then
        echo "$config_home/GIMP/$newest"
        return 0
    fi

    echo "$config_home/GIMP/3.0"
    return 0
}

# --- Main ---

echo "PhotoGIMP Installer"
echo "==================="

# Check that GIMP has been run at least once
GIMP_CONFIG=$(detect_gimp_config_dir)
echo "GIMP config directory: $GIMP_CONFIG"

if [ ! -d "$GIMP_CONFIG" ]; then
    echo ""
    echo "Config directory does not exist yet."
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

# Install desktop file
DESKTOP_SRC="$SCRIPT_DIR/.local/share/applications/org.gimp.GIMP.desktop"
DESKTOP_DST="$HOME/.local/share/applications/org.gimp.GIMP.desktop"

if [ -f "$DESKTOP_SRC" ]; then
    mkdir -p "$(dirname "$DESKTOP_DST")"
    # GIMP's window class is plain "gimp" -- it is not version-suffixed, on
    # 3.0 or 3.2. GIMP's own desktop entry ships StartupWMClass=gimp; check
    # with `xprop WM_CLASS` on a GIMP window. Deriving "gimp-3.2" from the
    # version leaves the taskbar grouping just as broken as "gimp-3.0" did.
    sed 's/^StartupWMClass=.*/StartupWMClass=gimp/' \
        "$DESKTOP_SRC" > "$DESKTOP_DST"
    echo "Desktop file installed."
fi

# Install icons
if [ -d "$SCRIPT_DIR/.local/share/icons" ]; then
    cp -a "$SCRIPT_DIR/.local/share/icons"/. "$HOME/.local/share/icons"/
    echo "Icons installed."
fi

echo ""
echo "Done! Start GIMP to use PhotoGIMP."
echo "To restore your previous settings: cp -a '$BACKUP'/. '$GIMP_CONFIG'/"
