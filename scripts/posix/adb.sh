#!/usr/bin/env bash
# adb.sh — Minimal ADB toolkit for macOS and Linux.
#
# Installs only what ADB needs (adb plus, on macOS, the bundled libraries) rather
# than the full platform-tools bundle that also ships fastboot, sqlite3, mke2fs
# and friends.
#
# Usage:
#   ./adb.sh setup     Download and install a minimal ADB into ../adb
#   ./adb.sh detect    Start the server and list attached devices
#   ./adb.sh prop <p>  Read a system property from the selected device
#   ./adb.sh shell <c> Run a shell command on the selected device
#   ./adb.sh connect <host:port>
#
# Env:
#   SERIAL       target device serial (default: the single attached device)
#   INSTALL_DIR  install location (default: ../adb relative to this script)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_DIR="${INSTALL_DIR:-$SCRIPT_DIR/../adb}"

# Google hosts one bundle for both macOS and Linux; the binary inside differs.
PLATFORM_TOOLS_URL="https://dl.google.com/android/repository/platform-tools-latest-{os}.zip"

die() { printf 'error: %s\n' "$*" >&2; exit 1; }

detect_os() {
    case "$(uname -s)" in
        Darwin) echo "darwin" ;;
        Linux)  echo "linux"  ;;
        *) die "unsupported platform: $(uname -s). Use the PowerShell scripts on Windows." ;;
    esac
}

require() {
    command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

adb_path() {
    if [ -x "$INSTALL_DIR/adb" ]; then
        printf '%s\n' "$INSTALL_DIR/adb"
        return
    fi
    if command -v adb >/dev/null 2>&1; then
        command -v adb
        return
    fi
    die "ADB not found. Run: $0 setup"
}


resolve_serial() {
    if [ -n "${SERIAL:-}" ]; then
        printf '%s\n' "$SERIAL"
        return
    fi
    local adb; adb="$(adb_path)"
    local serials
    serials="$("$adb" devices | awk 'NR>1 && $2=="device" {print $1}')" || true
    local count
    count="$(printf '%s\n' "$serials" | grep -c . || true)"

    if [ "$count" -eq 1 ] && [ -n "$serials" ]; then
        printf '%s\n' "$serials"
        return
    fi
    if [ "$count" -eq 0 ]; then
        die "no authorised device attached. See reference/error-catalog.md (E-DEVICE-404)."
    fi
    die "multiple devices attached ($(printf '%s' "$serials" | tr '\n' ' ')). Set SERIAL."
}

cmd_setup() {
    require curl
    require unzip

    local os url tmp stage
    os="$(detect_os)"
    url="${PLATFORM_TOOLS_URL/\{os\}/$os}"

    mkdir -p "$INSTALL_DIR"

    printf '[1/4] Downloading official platform-tools (%s)...\n' "$os"
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT
    curl -fsSL "$url" -o "$tmp/platform-tools.zip"

    printf '[2/4] Extracting...\n'
    unzip -q "$tmp/platform-tools.zip" -d "$tmp"

    printf '[3/4] Copying minimal set...\n'
    # adb alone on Linux. macOS builds link against sibling dylibs, so keep those.
    cp "$tmp/platform-tools/adb" "$INSTALL_DIR/adb"
    if [ "$os" = "darwin" ]; then
        # Copy every dylib the binary references and that ships in the bundle.
        for lib in "$tmp"/platform-tools/*.dylib; do
            [ -e "$lib" ] && cp "$lib" "$INSTALL_DIR/"
        done
    fi
    cp "$tmp/platform-tools/source.properties" "$INSTALL_DIR/" 2>/dev/null || true
    cp "$tmp/platform-tools/NOTICE.txt" "$INSTALL_DIR/" 2>/dev/null || true
    chmod +x "$INSTALL_DIR/adb"

    # macOS quarantine: a downloaded binary may carry the com.apple.quarantine
    # xattr and be refused on first run. Clear it for the files we installed.
    if [ "$os" = "darwin" ] && command -v xattr >/dev/null 2>&1; then
        printf '[3b/4] Clearing macOS quarantine attribute...\n'
        xattr -d com.apple.quarantine "$INSTALL_DIR"/* 2>/dev/null || true
    fi

    printf '[4/4] Verifying...\n'
    "$INSTALL_DIR/adb" version

    printf '\nInstalled to %s\n' "$INSTALL_DIR"
    printf 'Note: ADB stores keys in ~/.android, outside this folder.\n'
}

cmd_detect() {
    local adb; adb="$(adb_path)"
    "$adb" start-server >/dev/null 2>&1 || true
    printf '=== Attached devices ===\n'
    "$adb" devices -l
    printf '\nIf your TV is missing, see reference/device-connections.md\n'
}

cmd_prop() {
    [ $# -ge 1 ] || die "usage: $0 prop <property>"
    local serial; serial="$(resolve_serial)"
    "$(adb_path)" -s "$serial" shell getprop "$1"
}

cmd_shell() {
    [ $# -ge 1 ] || die "usage: $0 shell <command>"
    local serial; serial="$(resolve_serial)"
    "$(adb_path)" -s "$serial" shell "$*"
}

cmd_connect() {
    [ $# -ge 1 ] || die "usage: $0 connect <host:port>"
    "$(adb_path)" connect "$1"
}

main() {
    local action="${1:-detect}"
    shift || true
    case "$action" in
        setup)   cmd_setup "$@" ;;
        detect)  cmd_detect "$@" ;;
        prop)    cmd_prop "$@" ;;
        shell)   cmd_shell "$@" ;;
        connect) cmd_connect "$@" ;;
        *)       die "unknown action: $action (setup|detect|prop|shell|connect)" ;;
    esac
}

main "$@"
