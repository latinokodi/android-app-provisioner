#!/usr/bin/env bash
# launch-verify.sh — Launch apps and prove they actually started.
#
# "It installed" is not "it works". This resolves each app's real launcher
# activity (many apps do not expose a standard MAIN/LAUNCHER component), starts
# it with am start -W, then checks the crash buffer for a fresh entry.
#
# Usage:
#   ./launch-verify.sh <package> [package2 ...]
#
# Env:
#   SERIAL       target device serial
#   WAIT_SECONDS settle time before reading the crash buffer (default 4)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ADB_LOCAL="$SCRIPT_DIR/../adb/adb"

die() { printf 'error: %s\n' "$*" >&2; exit 1; }
ok() { printf '\033[32m%s\033[0m\n' "$*"; }
warn() { printf '\033[33m%s\033[0m\n' "$*"; }
err() { printf '\033[31m%s\033[0m\n' "$*"; }
dim() { printf '\033[2m%s\033[0m\n' "$*"; }

adb_bin() {
    if [ -x "$ADB_LOCAL" ]; then
        printf '%s\n' "$ADB_LOCAL"
    elif command -v adb >/dev/null 2>&1; then
        command -v adb
    else
        die "ADB not found. Run: $SCRIPT_DIR/adb.sh setup"
    fi
}

main() {
    [ $# -ge 1 ] || die "usage: $0 <package> [package2 ...]"

    local adb; adb="$(adb_bin)"
    local wait_s="${WAIT_SECONDS:-4}"
    local target=()
    [ -n "${SERIAL:-}" ] && target=(-s "$SERIAL")

    local crash_before
    crash_before="$("$adb" "${target[@]}" logcat -d -b crash -t 1 2>/dev/null || true)"

    local bad=0
    local pkg resolve component start started crashed already

    for pkg in "$@"; do
        printf '\n\033[36m=== %s ===\033[0m\n' "$pkg"

        # Not every app declares MAIN/LAUNCHER. Ask the system.
        resolve="$("$adb" "${target[@]}" shell \
            cmd package resolve-activity --brief -c android.intent.category.LAUNCHER "$pkg" 2>/dev/null \
            | tr -d '\r' || true)"

        component="$(printf '%s\n' "$resolve" | sed -n 's/.*\([A-Za-z0-9_.]*\/[A-Za-z0-9_.$]*\).*/\1/p' | head -1)"

        if [ -z "$component" ]; then
            warn '  no launcher activity resolved'
            bad=$((bad + 1))
            continue
        fi
        dim "  component: $component"

        start="$("$adb" "${target[@]}" shell am start -W -n "$component" 2>&1 || true)"
        started=no
        already=no
        printf '%s' "$start" | grep -q 'Status: ok' && started=yes
        printf '%s' "$start" | grep -q 'currently running top-most instance' && already=yes

        if [ "$started" = yes ]; then
            if [ "$already" = yes ]; then
                ok '  start: already running'
            else
                ok '  start: OK'
            fi
        else
            err '  start: FAILED'
            printf '%s\n' "$start" | sed 's/^/  /' >&2
            bad=$((bad + 1))
        fi

        sleep "$wait_s"

        local crash_now
        crash_now="$("$adb" "${target[@]}" logcat -d -b crash -t 1 2>/dev/null || true)"
        crashed=no
        if [ "$crash_now" != "$crash_before" ] && printf '%s' "$crash_now" | grep -q "$pkg"; then
            crashed=yes
            err '  crash buffer: NEW ENTRY for this package'
            bad=$((bad + 1))
        else
            ok '  crash buffer: clean'
        fi
    done

    printf '\n'
    if [ "$bad" -gt 0 ]; then
        warn "$bad issue(s). See reference/error-catalog.md -> E-APP-NO-LAUNCHER / E-APP-CRASH"
        exit 1
    fi
    ok 'All apps launched cleanly.'
}

main "$@"
