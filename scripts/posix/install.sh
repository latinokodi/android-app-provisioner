#!/usr/bin/env bash
# install.sh — Install every APK in a directory, with per-app result reporting.
#
# Installs each .apk with -r (replace) and -g (grant runtime permissions), reports
# Success/Failure individually, and does not abort the batch when one app fails: a
# single bad APK should not leave the rest uninstalled.
#
# Usage:
#   ./install.sh <apk-dir> [glob]
#   ./install.sh ../apks 'kodi*'
#
# Env:
#   SERIAL     target device serial
#   NO_GRANT   1 to skip -g (do not auto-grant permissions)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ADB_SH="$SCRIPT_DIR/adb.sh"
ADB_LOCAL="$SCRIPT_DIR/../adb/adb"

die() { printf 'error: %s\n' "$*" >&2; exit 1; }
ok() { printf '\033[32m%s\033[0m\n' "$*"; }
warn() { printf '\033[33m%s\033[0m\n' "$*"; }

adb_bin() {
    if [ -x "$ADB_LOCAL" ]; then
        printf '%s\n' "$ADB_LOCAL"
    elif command -v adb >/dev/null 2>&1; then
        command -v adb
    else
        die "ADB not found. Run: $ADB_SH setup"
    fi
}

main() {
    local dir="${1:-}"
    local pattern="${2:-*.apk}"
    [ -n "$dir" ] || die "usage: $0 <apk-dir> [glob]"
    [ -d "$dir" ] || die "not a directory: $dir"

    local adb; adb="$(adb_bin)"

    local target=()
    if [ -n "${SERIAL:-}" ]; then
        target=(-s "$SERIAL")
    fi

    # Collect matches via shell globbing, shopt nullglob so no-match gives empty.
    # SC2206 is wrong here: the word-splitting is the point - the glob is meant to
    # expand to N files. nullglob makes a no-match yield an empty array, not a
    # literal pattern, and the count check below catches that.
    shopt -s nullglob
    # shellcheck disable=SC2206
    local apks=("$dir"/$pattern)
    shopt -u nullglob
    [ "${#apks[@]}" -gt 0 ] || die "no APKs matching '$pattern' in $dir"

    printf '\033[36mInstalling %d package(s)...\033[0m\n\n' "${#apks[@]}"

    local failed=0
    local apk name raw text status reason size

    for apk in "${apks[@]}"; do
        name="$(basename "$apk")"
        size="$(awk -v b="$(wc -c < "$apk")" 'BEGIN{printf "%.2f", b/1048576}')"
        printf '[%s] %s MB\n' "$name" "$size"

        local flags=()
        [ "${NO_GRANT:-0}" = "1" ] || flags+=(-g)
        flags+=(-r)

        # Capture both streams; adb writes "Success" on stdout and failures on stderr.
        raw="$("$adb" "${target[@]}" install "${flags[@]}" "$apk" 2>&1 || true)"
        text="$(printf '%s' "$raw" | tr -d '\r')"

        if printf '%s' "$text" | grep -q '^Success'; then
            status=OK
            printf '  \033[32mSuccess\033[0m\n'
        else
            status=FAILED
            failed=$((failed + 1))
            reason="$(printf '%s' "$text" | grep -oE 'INSTALL_FAILED_[A-Z_]+|Failure \[[^]]+\]|Error: .+' | head -1 || true)"
            [ -n "$reason" ] || reason="$(printf '%s' "$text" | tail -1)"
            printf '  \033[31m%s\033[0m\n' "$status"
            printf '  %s\n' "$reason"
        fi
    done

    printf '\n'
    if [ "$failed" -gt 0 ]; then
        warn "$failed install(s) failed. See reference/error-catalog.md:"
        printf '  E-INSTALL-ABI    INSTALL_FAILED_NO_MATCHING_ABIS  -> wrong architecture\n'
        printf '  E-INSTALL-DOWN   INSTALL_FAILED_VERSION_DOWNGRADE -> remove the newer build first\n'
        printf '  E-INSTALL-EXIST  INSTALL_FAILED_UPDATE_INCOMPATIBLE -> signature mismatch, uninstall first\n'
        printf '  E-INSTALL-SDK    INSTALL_FAILED_OLDER_SDK         -> APK needs a newer Android\n'
        printf '  E-INSTALL-VERIFY INSTALL_FAILED_VERIFICATION_FAILURE -> firmware refuses sideloads\n'
        printf '  E-INSTALL-STORAGE INSTALL_FAILED_INSUFFICIENT_STORAGE -> device full\n'
        exit 1
    fi
    ok 'All installs succeeded.'
}

main "$@"
