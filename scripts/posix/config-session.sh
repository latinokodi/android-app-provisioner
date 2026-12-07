#!/usr/bin/env bash
# config-session.sh - What a given workflow needs from VARIABLES.txt, masked.
#
# POSIX twin of config-session.ps1. Same requirements, same masked output, so an
# agent on macOS or Linux asks for exactly the same things as one on Windows.
#
#   ./config-session.sh <workflow> [--json] [--file PATH]
#
#   workflow  auth | addons | stack | debrid | kodi | all
#   (default) human-readable, values masked; --json for machine output
#   --json    machine-readable
#   --file    read a specific VARIABLES.txt instead of the default location
#
# Exit: 0 when the workflow's requirements are met, 1 when anything is missing.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TARGET="${VARIABLES_FILE:-$ROOT/VARIABLES.txt}"

WORKFLOW="all"
JSON=0

while [ $# -gt 0 ]; do
    case "$1" in
        auth|addons|stack|debrid|kodi|all) WORKFLOW="$1" ;;
        --json) JSON=1 ;;
        --file) shift; TARGET="${1:-}" ;;
        -h|--help) sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) printf 'unknown argument: %s\n' "$1" >&2; exit 2 ;;
    esac
    shift
done

[ -f "$TARGET" ] || { printf 'VARIABLES.txt not found at %s\nRun: ./variables.sh init\n' "$TARGET" >&2; exit 1; }

# Read a key's value; empty when absent or empty. The file format is KEY=value,
# one per line, # for comments - the same contract variables.sh enforces.
get_var() {
    awk -v k="$1" '
        /^[[:space:]]*#/ { next }
        {
            i = index($0, "=")
            if (i == 0) next
            key = substr($0, 1, i - 1)
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", key)
            if (key == k) { v = substr($0, i + 1); gsub(/^[[:space:]]+|[[:space:]]+$/, "", v); print v; exit }
        }
    ' "$TARGET"
}

has_var() { [ -n "$(get_var "$1")" ]; }

# Mask a value without ever printing it: emails keep the domain shape, URLs keep
# their scheme+host, everything else shows only its length.
mask() {
    local kind="$1" v="$2"
    case "$kind" in
        email)
            local user="${v%%@*}" dom="${v#*@}"
            if [ "$user" = "$v" ]; then printf '%s' "***" ; else printf '%s***@%s' "${user:0:1}" "$dom"; fi ;;
        url)
            printf '%s' "${v%%/}***" ;;
        *)
            printf '*** (%d chars)' "${#v}" ;;
    esac
}

# --- requirements, mirroring config-session.ps1 exactly ---------------------
# Each line: workflow|required (comma list)|anyof groups (semicolon, comma each)|optional
REQS='
auth|ACCOUNT_EMAIL|REFRESH_TOKEN,ACCOUNT_PASSWORD|
addons|MANIFEST_PRIMARY||MANIFEST_SECONDARY
stack|INSTANCE_URL,AIO_USER_UUID||DEBRID_API_KEY,TMDB_API_KEY,TVDB_API_KEY,FANART_API_KEY,MDBLIST_API_KEY
debrid|DEBRID_PROVIDER,DEBRID_API_KEY||
kodi|KODI_WEB_URL||KODI_WEB_USER,KODI_WEB_PASS
all|||
'

row="$(printf '%s\n' "$REQS" | grep -E "^${WORKFLOW}\|" || true)"
[ -n "$row" ] || { printf 'unknown workflow: %s\n' "$WORKFLOW" >&2; exit 2; }

REQ="$(printf '%s' "$row" | cut -d'|' -f2)"
ANYOF="$(printf '%s' "$row" | cut -d'|' -f3)"
OPT="$(printf '%s' "$row" | cut -d'|' -f4)"

present_keys=()
missing=()

if [ -n "$REQ" ]; then
    IFS=',' read -r -a _req <<< "$REQ"
    for k in "${_req[@]}"; do
        [ -n "$k" ] || continue
        if has_var "$k"; then present_keys+=("$k"); else missing+=("$k"); fi
    done
fi

if [ -n "$ANYOF" ]; then
    IFS=';' read -r -a _groups <<< "$ANYOF"
    for g in "${_groups[@]}"; do
        [ -n "$g" ] || continue
        found=""
        IFS=',' read -r -a _cand <<< "$g"
        for c in "${_cand[@]}"; do
            [ -n "$c" ] || continue
            if has_var "$c"; then found="$c"; break; fi
        done
        if [ -n "$found" ]; then present_keys+=("$found"); else missing+=("one of: ${g//,/ }"); fi
    done
fi

if [ -n "$OPT" ]; then
    IFS=',' read -r -a _opt <<< "$OPT"
    for k in "${_opt[@]}"; do
        [ -n "$k" ] || continue
        has_var "$k" && present_keys+=("$k")
    done
fi

# --- output ---------------------------------------------------------------
if [ "$JSON" = "1" ]; then
    printf '{'
    printf '"workflow":"%s","values":{' "$WORKFLOW"
    first=1
    for k in "${present_keys[@]:-}"; do
        [ -n "$k" ] || continue
        [ "$first" = "1" ] || printf ','
        first=0
        printf '"%s":"%s"' "$k" "$(printf '%s' "$(get_var "$k")" | sed 's/"/\\"/g')"
    done
    printf '},"missing":['
    first=1
    for m in "${missing[@]:-}"; do
        [ -n "$m" ] || continue
        [ "$first" = "1" ] || printf ','
        first=0
        printf '"%s"' "$m"
    done
    printf ']}\n'
else
    printf '\033[36mWorkflow: %s\033[0m\n\n' "$WORKFLOW"
    if [ ${#present_keys[@]} -gt 0 ]; then
        printf '\033[32mAvailable:\033[0m\n'
        for k in "${present_keys[@]}"; do
            case "$k" in
                *EMAIL*) kind=email ;;
                *URL*)   kind=url ;;
                *)       kind=secret ;;
            esac
            printf '  %-22s %s\n' "$k" "$(mask "$kind" "$(get_var "$k")")"
        done
        printf '\n'
    else
        printf 'Nothing resolved for this workflow.\n\n'
    fi
    if [ ${#missing[@]} -gt 0 ]; then
        printf '\033[33mMissing:\033[0m\n'
        for m in "${missing[@]}"; do printf '  %s\n' "$m"; done
        printf '\nAsk the user to add these to VARIABLES.txt, or choose the path that\n'
        printf 'needs no credentials (sign in through the app once and reuse the session).\n'
    fi
fi

[ ${#missing[@]} -eq 0 ] || exit 1
exit 0
