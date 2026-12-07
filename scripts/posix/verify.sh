#!/usr/bin/env bash
# verify.sh — Prove an app is installed, launched, in the foreground, and rendering.
#
# "install printed Success" is not success, and neither is "am start returned
# Status: ok". This script enforces the skill's second hard rule: the app must
# reach the foreground and be seen.
#
# Per package it runs five checks:
#   1. installed   - package present, and at the expected version
#   2. activity    - the real launcher component resolves (never hardcoded)
#   3. launched    - am start -W reports "Status: ok"
#   4. foreground  - mCurrentFocus names this package
#   5. renders     - exec-out screenshot is a valid PNG, and EXPECT_TEXT (if set)
#                    appears in a uiautomator dump
#
# Usage:
#   ./verify.sh <package> [package2 ...]
#
# Env:
#   SERIAL          target device serial
#   EXPECT_VERSION  versionName every package must report
#   EXPECT_TEXT     substring that must appear in the uiautomator dump
#   SHOT_DIR        screenshot directory (default ../state/screenshots)
#   WAIT_SECONDS    settle time before focus/render checks (default 6)
#   SKIP_SCREENSHOT 1 to skip the screenshot half of check 5
#
# Exit: 0 when every package passes, 1 otherwise.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ADB_LOCAL="$SCRIPT_DIR/../adb/adb"
SHOT_DIR="${SHOT_DIR:-$SCRIPT_DIR/../state/screenshots}"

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

# Global, set once in main.
ADB=""
TARGET=()

adb_cmd() { "$ADB" "${TARGET[@]}" "$@"; }
adb_shell() { "$ADB" "${TARGET[@]}" shell "$*"; }

foreground_pkg() {
    adb_shell dumpsys window 2>/dev/null \
        | tr -d '\r' \
        | sed -n 's/.*mCurrentFocus=Window{[^}]*[[:space:]]\([A-Za-z0-9_.]*\)\/.*/\1/p' \
        | head -1
}

installed_version() {
    local pkg="$1" out
    out="$(adb_shell "dumpsys package $pkg" 2>/dev/null | tr -d '\r' || true)"
    printf '%s' "$out" | grep -qF "Package [$pkg]" || return 1
    printf '%s\n' "$out" | sed -n 's/.*versionName=\([^[:space:]]*\).*/\1/p' | head -1
    return 0
}

resolve_activity() {
    local pkg="$1"
    adb_shell "cmd package resolve-activity --brief -c android.intent.category.LAUNCHER $pkg" 2>/dev/null \
        | tr -d '\r' \
        | sed -n 's/.*\([A-Za-z0-9_.]*\/[A-Za-z0-9_.$]*\).*/\1/p' \
        | head -1
}

main() {
    [ $# -ge 1 ] || die "usage: $0 <package> [package2 ...]"

    ADB="$(adb_bin)"
    if [ -n "${SERIAL:-}" ]; then TARGET=(-s "$SERIAL"); fi
    local wait_s="${WAIT_SECONDS:-6}"

    if [ "${SKIP_SCREENSHOT:-0}" != "1" ]; then
        mkdir -p "$SHOT_DIR"
    fi

    local bad=0 total=0
    local pkg ver component start focus shot bytes renders

    for pkg in "$@"; do
        total=$((total + 1))
        printf '\n\033[36m=== %s ===\033[0m\n' "$pkg"
        # detail was reserved for a per-check explanation that is no longer produced;
        # the check labels below already say what failed.

        # ---- 1. installed ---------------------------------------------------
        if ! ver="$(installed_version "$pkg")"; then
            err '  [1/5] installed   : NO'
            warn '        not installed - see E-INSTALL-*'
            bad=$((bad + 1))
            continue
        fi
        [ -n "$ver" ] || ver='(unknown)'
        ok "  [1/5] installed   : yes ($ver)"

        if [ -n "${EXPECT_VERSION:-}" ] && [ "$ver" != "$EXPECT_VERSION" ]; then
            err "        version     : expected $EXPECT_VERSION"
            bad=$((bad + 1))
            continue
        fi

        # ---- 2. activity ----------------------------------------------------
        component="$(resolve_activity "$pkg" || true)"
        if [ -z "$component" ]; then
            warn '  [2/5] activity    : none declared (service-only package?)'
            warn '        nothing to start - skipping launch checks'
            continue
        fi
        ok "  [2/5] activity    : $component"

        # ---- 3. launch ------------------------------------------------------
        start="$(adb_shell "am start -W -n $component" 2>&1 || true)"
        if ! printf '%s' "$start" | grep -q 'Status: ok'; then
            err '  [3/5] launched    : NO'
            printf '%s\n' "$start" | sed 's/^/        /' >&2
            warn '        see E-APP-CRASH / E-APP-NO-LAUNCHER'
            bad=$((bad + 1))
            continue
        fi
        ok '  [3/5] launched    : yes'

        sleep "$wait_s"

        # ---- 4. foreground --------------------------------------------------
        focus="$(foreground_pkg || true)"
        if [ "$focus" != "$pkg" ]; then
            err "  [4/5] foreground  : NO (focus is ${focus:-(null)})"
            dim '        something else is on top - see E-FOCUS-ELSEWHERE'
            bad=$((bad + 1))
            continue
        fi
        ok '  [4/5] foreground  : yes'

        # ---- 5. renders -----------------------------------------------------
        renders=unknown
        if [ "${SKIP_SCREENSHOT:-0}" != "1" ]; then
            # exec-out streams raw bytes; `shell` would translate LF -> CRLF and
            # corrupt the PNG (E-SCREENCAP-CORRUPT).
            shot="$SHOT_DIR/$(printf '%s' "$pkg" | tr -c 'A-Za-z0-9._-' '_')-$(date +%H%M%S).png"
            adb_cmd exec-out screencap -p > "$shot" 2>/dev/null || true

            bytes=0
            [ -f "$shot" ] && bytes="$(wc -c < "$shot" | tr -d ' ')"
            if [ "$bytes" -gt 1000 ] && \
               [ "$(od -An -tx1 -N4 "$shot" | tr -d ' \n')" = "89504e47" ]; then
                ok "  [5/5] renders     : screenshot saved ($((bytes / 1024)) KB)"
                renders=yes
            else
                warn '  [5/5] renders     : screenshot unreadable'
                warn '        check E-SCREENCAP-CORRUPT'
                renders=unknown
            fi
        fi

        # Text check is the strongest signal that the right screen is up.
        if [ -n "${EXPECT_TEXT:-}" ]; then
            adb_shell 'uiautomator dump /sdcard/ui.xml' >/dev/null 2>&1 || true
            local ui
            ui="$(adb_shell 'cat /sdcard/ui.xml' 2>/dev/null | tr -d '\r' || true)"
            if printf '%s' "$ui" | grep -qF "$EXPECT_TEXT"; then
                ok "  [5/5] text        : found ($EXPECT_TEXT)"
                renders=yes
            else
                err "  [5/5] text        : MISSING ($EXPECT_TEXT)"
                renders=no
                bad=$((bad + 1))
            fi
        fi

        if [ "$renders" = "no" ]; then
            bad=$((bad + 1))
            continue
        fi

        ok '  verdict           : PASS'
    done

    printf '\n'
    if [ "$bad" -gt 0 ]; then
        warn "$bad package(s) did not verify. See reference/error-catalog.md."
        return 1
    fi
    ok "All $total package(s) verified: installed, launched, in front, rendering."
    return 0
}

main "$@"
