#!/usr/bin/env bash
# setup.sh — Turn an installed app into a configured one, by asking at each step.
#
# Every app has post-install setup (an account, a folder, a permission, a dock).
# The steps live in reference/registry/apps.yaml under `setup:`, classified as:
#
#   auto    the toolkit can do it over adb
#   manual  only the user can, on the device
#   offer   optional; ask rather than assume
#
# This prints the plan, runs the `auto` steps only when asked, and verifies them
# where the registry records a check.
#
# Usage:
#   ./setup.sh <app-id|package> [...]     plan for those apps
#   ./setup.sh --all                      every installed app in the registry
#   ./setup.sh <app> --run                apply the auto steps
#   ./setup.sh <app> --only manual        just show what the user must do
#   ./setup.sh <app> --run --yes          no per-step prompt
#
# Env:
#   SERIAL   target device

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REGISTRY="$SCRIPT_DIR/../../reference/registry/apps.yaml"
ADB_LOCAL="$SCRIPT_DIR/../adb/adb"

die() { printf 'error: %s\n' "$*" >&2; exit 1; }
ok() { printf '\033[32m%s\033[0m\n' "$*"; }
warn() { printf '\033[33m%s\033[0m\n' "$*"; }
dim() { printf '\033[2m%s\033[0m\n' "$*"; }
err() { printf '\033[31m%s\033[0m\n' "$*"; }

[ -f "$REGISTRY" ] || die "registry not found: $REGISTRY"

adb_bin() {
    # $ADB first: it is the documented override, and it is what lets this run from
    # WSL against a Windows-side adb.exe.
    if [ -n "${ADB:-}" ] && [ -x "$ADB" ]; then printf '%s\n' "$ADB"
    elif [ -x "$ADB_LOCAL" ]; then printf '%s\n' "$ADB_LOCAL"
    elif [ -x "$ADB_LOCAL.exe" ]; then printf '%s\n' "$ADB_LOCAL.exe"
    elif command -v adb >/dev/null 2>&1; then command -v adb
    else die "ADB not found. Run: $SCRIPT_DIR/adb.sh setup"; fi
}
ADB_BIN="$(adb_bin)"
TARGET=()
[ -n "${SERIAL:-}" ] && TARGET=(-s "$SERIAL")
adb_shell() { "$ADB_BIN" "${TARGET[@]}" shell "$*"; }

# --- args -----------------------------------------------------------------
ALL=0; RUN=0; YES=0; ONLY=""; WANT=()
while [ $# -gt 0 ]; do
    case "$1" in
        --all)  ALL=1; shift ;;
        --run)  RUN=1; shift ;;
        --yes|-y) YES=1; shift ;;
        --only) ONLY="${2:-}"; shift 2 ;;
        -h|--help) sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        -*) die "unknown option: $1" ;;
        *)  WANT+=("$1"); shift ;;
    esac
done

[ "$ALL" = "1" ] || [ "${#WANT[@]}" -gt 0 ] || die "usage: $0 <app-id> [...] | --all [--run]"

# --- registry reading -----------------------------------------------------
# Emits: app|id|name|package     for app headers
#        step|app|<field>|<value>  for setup-step fields
read_registry() {
    awk '
        /^[[:space:]]*#/ { next }
        /^  - id: / {
            id=$3; gsub(/["\x27]/,"",id); app=id; ins=0
            # Same 4-field shape as every other row, so lookups have one layout.
            printf "app|%s|id|%s\n", id, id
            next
        }
        /^    setup:[[:space:]]*$/ { ins=1; next }
        /^    [a-zA-Z0-9_]+:/ && !/^      / { ins=0 }
        ins && /^      - step: / {
            v=$0; sub(/^ *- step:[[:space:]]*/,"",v); gsub(/"/,"",v)
            print "step|" app "|step|" v
            next
        }
        ins && /^        [a-zA-Z0-9_]+:/ {
            line=$0; sub(/^        /,"",line)
            f=line; sub(/:.*/,"",f)
            v=line; sub(/^[^:]*:[[:space:]]*/,"",v)
            gsub(/^"|"$/,"",v)
            print "step|" app "|" f "|" v
            next
        }
        /^    [a-zA-Z0-9_]+:/ {
            line=$0; sub(/^    /,"",line)
            f=line; sub(/:.*/,"",f)
            v=line; sub(/^[^:]*:[[:space:]]*/,"",v)
            gsub(/^"|"$/,"",v)
            printf "app|%s|%s|%s\n", app, f, v
        }
    ' "$REGISTRY"
}

REG="$(read_registry)"

app_field() {
    printf '%s\n' "$REG" | awk -F'|' -v a="$1" -v f="$2" '$1=="app" && $2==a && $3==f {print $4}' | awk 'NR==1'
}

# Prints one step as "step|kind|what|how|why|check|expect" for a given app+index.
step_at() {
    local app="$1" want="$2"
    printf '%s\n' "$REG" | awk -F'|' -v a="$app" -v w="$want" '
        $1!="step" || $2!=a { next }
        $3=="step" { n++; if (n==w) cur=1; else cur=0; next }
        cur { f[$3]=$4 }
        END {
            if (n < w) exit 1
            printf "%s|%s|%s|%s|%s|%s|%s\n", f["step"], f["kind"], f["what"], f["how"], f["why"], f["check"], f["expect"]
        }
    '
}

step_count() {
    printf '%s\n' "$REG" | awk -F'|' -v a="$1" '$1=="step" && $2==a && $3=="step"' | wc -l | tr -d ' '
}

# --- which apps -----------------------------------------------------------
INSTALLED="$("$ADB_BIN" "${TARGET[@]}" shell pm list packages -3 2>/dev/null | tr -d '\r' | sed 's/^package://' || true)"
is_installed() { printf '%s\n' "$INSTALLED" | grep -qx "$1"; }

if [ "$ALL" = "1" ]; then
    APPS="$(printf '%s\n' "$REG" | awk -F'|' '$1=="app" && $3=="id" {print $4}')"
else
    APPS=""
    for w in "${WANT[@]}"; do
        # Accept id, package or name.
        hit="$(printf '%s\n' "$REG" | awk -F'|' -v w="$w" '
            $1=="app" && $3=="id" && $4==w { print $2; exit }
        ')"
        if [ -z "$hit" ]; then
            hit="$(printf '%s\n' "$REG" | awk -F'|' -v w="$w" '
                $1=="app" && ($3=="package" || $3=="name") && $4==w { print $2; exit }
            ')"
        fi
        [ -n "$hit" ] || { warn "no app '$w' in the registry - skipping"; continue; }
        APPS="$APPS"$'\n'"$hit"
    done
    APPS="$(printf '%s' "$APPS" | sed '/^$/d')"
fi

[ -n "$APPS" ] || { warn "nothing to configure"; exit 0; }

# --- walk it --------------------------------------------------------------
applied=0; failed=0; touched=0
while IFS= read -r app; do
    [ -n "$app" ] || continue
    name="$(app_field "$app" name)"; [ -n "$name" ] || name="$app"
    pkg="$(app_field "$app" package)"

    if [ "$ALL" = "1" ] && ! is_installed "$pkg"; then continue; fi

    n="$(step_count "$app")"
    printf '\n\033[36m=== %s  [%s] ===\033[0m\n' "$name" "$pkg"

    if ! is_installed "$pkg"; then
        warn '  Not installed on this device - install it first (Phase 3), then come back.'
        continue
    fi
    if [ "$n" = "0" ]; then
        dim '  No setup steps recorded for this app.'
        continue
    fi

    touched=$((touched + 1))
    i=1
    while [ "$i" -le "$n" ]; do
        line="$(step_at "$app" "$i" || true)"
        [ -n "$line" ] || break
        IFS='|' read -r _step kind what how why check expect <<< "$line"

        [ -n "$ONLY" ] && [ "$kind" != "$ONLY" ] && { i=$((i + 1)); continue; }

        case "$kind" in
            auto)   label='toolkit '; col='\033[32m' ;;
            manual) label='YOU     '; col='\033[33m' ;;
            offer)  label='optional'; col='\033[2m' ;;
            *)      label="$kind"; col='' ;;
        esac

        printf "  [%d] ${col}%s\033[0m  %s\n" "$i" "$label" "$what"
        dim "       how: $how"
        [ -n "$why" ] && dim "       why: $why"

        if [ "$kind" = "auto" ] && [ "$RUN" = "1" ]; then
            # The registry writes these as:  adb shell "cmd ..."
            # The quotes are for a human shell, not for adb.
            cmd=""
            if printf '%s' "$how" | grep -qE 'adb (shell|pull|push|install) '; then
                verb="$(printf '%s' "$how" | sed -nE 's/.*adb (shell|pull|push|install) .*/\1/p')"
                cmd="$(printf '%s' "$how" | sed -E 's/.*adb (shell|pull|push|install)[[:space:]]+//')"
                # Strip one surrounding pair of quotes if present. The registry quotes
                # commands for a human's shell; adb must not receive the quotes.
                cmd="$(printf '%s' "$cmd" | sed -E 's/^"//; s/"$//')"
            fi

            if [ -z "$cmd" ]; then
                dim '       (no automatable command recorded - treat as manual)'
            else
                go=1
                if [ "$YES" != "1" ]; then
                    printf '       Run this now? [y/N] '
                    read -r answer
                    case "$answer" in [Yy]*) go=1 ;; *) go=0 ;; esac
                fi
                if [ "$go" = "1" ]; then
                    dim "       > adb $verb $cmd"
                    out="$("$ADB_BIN" "${TARGET[@]}" "$verb" "$cmd" 2>&1 | tr -d '\r' || true)"
                    [ -n "$out" ] && dim "       $out"

                    verdict=applied
                    # A shell-level complaint means the command never ran. `no closing
                    # quote` is the one this bit us with: the quoting was wrong, adb
                    # returned 0, and the step looked applied.
                    case "$out" in
                        *Exception*|*Error*|*denied*|*"not found"*|*"not allowed"*|*"no closing quote"*|*syntax*error*|*"unexpected token"*)
                            verdict=failed ;;
                    esac

                    if [ -n "$check" ] && [ "$verdict" = "applied" ]; then
                        chk="$(printf '%s' "$check" | sed -E 's/^adb shell[[:space:]]+//')"
                        cout="$("$ADB_BIN" "${TARGET[@]}" shell "$chk" 2>&1 | tr -d '\r' || true)"
                        if [ -n "$expect" ]; then
                            printf '%s' "$cout" | grep -qF "$expect" || verdict=unverified
                        fi
                    fi

                    case "$verdict" in
                        applied)    applied=$((applied + 1)) ;;
                        *)
                            err "       $verdict"
                            failed=$((failed + 1))
                            ;;
                    esac
                else
                    dim '       skipped'
                fi
            fi
        fi

        i=$((i + 1))
    done
done <<EOF
$APPS
EOF

printf '\n'
[ "$RUN" = "1" ] || dim 'Plan only. Re-run with --run to apply the toolkit-step commands.'
if [ "$failed" -gt 0 ]; then
    warn "$applied toolkit step(s) applied, $failed failed."
    exit 1
fi
ok "$applied toolkit step(s) applied, 0 failed."
dim 'Anything labelled YOU needs the user to act on the device - do not report it done for them.'
exit 0
