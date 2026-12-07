#!/usr/bin/env bash
# variables.sh — Create, validate, and audit the central VARIABLES.txt file.
#
# VARIABLES.txt holds the operator's accounts, API keys and manifest URLs. This
# script scaffolds it, validates it without ever printing secret values, and
# reports the path in use.
#
# Parsing rules enforced here (mirrored in the PowerShell version):
#   * split on the FIRST '=' only   -> manifest URLs contain '=' in query strings
#   * trim whitespace              -> copy-paste artefacts
#   * skip blank lines and '#'
#   * tolerate a UTF-8 BOM         -> editors add one silently
#   * treat every value as opaque  -> no interpolation, no quote stripping
#
# Lookups read the file with awk instead of a shell read-loop so that they never
# consume the caller's stdin, and so the script stays compatible with the bash
# 3.2 that ships with macOS (no associative arrays, no ${var,,}).
#
# Usage:
#   ./variables.sh init     create VARIABLES.txt from the template
#   ./variables.sh check    validate presence and format
#   ./variables.sh show     list names with masked fingerprints
#   ./variables.sh path     print the resolved path
#
# Env:
#   VARIABLES_FILE   override the path (default ../VARIABLES.txt)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Two levels up: scripts/posix/ -> scripts/ -> repo root. This used to be one
# level, which put the file in scripts/ and made `check` report "not found" even
# when the operator had created it at the root. Every other posix script uses
# ../../ for the same reason.
TARGET="${VARIABLES_FILE:-$SCRIPT_DIR/../../VARIABLES.txt}"

die() { printf 'error: %s\n' "$*" >&2; exit 1; }
ok() { printf '\033[32m%s\033[0m\n' "$*"; }
warn() { printf '\033[33m%s\033[0m\n' "$*"; }
dim() { printf '\033[2m%s\033[0m\n' "$*"; }

# name|required|kind|note
SCHEMA=$(cat <<'EOF'
ACCOUNT_EMAIL|0|email|Sign-in e-mail for a cloud-synced client
ACCOUNT_PASSWORD|0|secret|Prefer a refresh token or manual login instead
REFRESH_TOKEN|0|secret|Shortest-lived credential; preferred over a password
TMDB_API_KEY|0|key|Metadata provider key
TVDB_API_KEY|0|key|Alternative art provider; required only if selected
FANART_API_KEY|0|key|Required when an art provider is set to fanart
MDBLIST_API_KEY|0|key|Ratings provider key
INSTANCE_URL|0|url|AIOStreams instance base URL
AIO_USER_UUID|0|secret|AIOStreams user id for the config API
MANIFEST_PRIMARY|0|url|Primary addon manifest
MANIFEST_SECONDARY|0|url|Secondary addon manifest
DEBRID_PROVIDER|0|text|realdebrid | torbox | premiumize | easynews
DEBRID_API_KEY|0|secret|Debrid provider API token
KODI_WEB_URL|0|url|Optional Kodi JSON-RPC endpoint
KODI_WEB_USER|0|text|Kodi web server username
KODI_WEB_PASS|0|secret|Kodi web server password
PAIR_CODE|0|secret|6-digit wireless-debugging code; prefer the env var
EOF
)

# Returns the value for KEY, or empty if absent. Never reads stdin.
#
# Later occurrences win, matching the PowerShell implementation and the usual
# .env convention: appending an override to the file works. A duplicate key is
# reported by `check`, because two different values for one name is almost always
# a mistake rather than an intent.
value_of() {
    [ -f "$TARGET" ] || return 0
    LC_ALL=C awk -v want="$1" '
        NR == 1 { sub(/^\xEF\xBB\xBF/, "") }        # strip UTF-8 BOM
        {
            line = $0
            if (line ~ /^[[:space:]]*#/) next
            eq = index(line, "=")
            if (eq == 0) next
            key = substr(line, 1, eq - 1)
            val = substr(line, eq + 1)
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", key)
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", val)
            if (key == want) found = val    # do not exit: last one wins
        }
        END { if (found != "") print found }
    ' "$TARGET"
}

# Prints keys that appear more than once, one per line.
duplicate_keys() {
    [ -f "$TARGET" ] || return 0
    LC_ALL=C awk '
        NR == 1 { sub(/^\xEF\xBB\xBF/, "") }
        {
            line = $0
            if (line ~ /^[[:space:]]*#/) next
            eq = index(line, "=")
            if (eq == 0) next
            key = substr(line, 1, eq - 1)
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", key)
            if (key != "") count[key]++
        }
        END { for (k in count) if (count[k] > 1) print k }
    ' "$TARGET" | sort
}

# 0 if KEY is present (even with an empty value), 1 otherwise.
has_key() {
    [ -f "$TARGET" ] || return 1
    LC_ALL=C awk -v want="$1" '
        NR == 1 { sub(/^\xEF\xBB\xBF/, "") }
        {
            line = $0
            if (line ~ /^[[:space:]]*#/) next
            eq = index(line, "=")
            if (eq == 0) next
            key = substr(line, 1, eq - 1)
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", key)
            if (key == want) { found = 1; exit }
        }
        END { exit(found ? 0 : 1) }
    ' "$TARGET"
}

# Prints every "KEY<TAB>value" pair. Uses awk, so stdin stays untouched.
all_keys() {
    [ -f "$TARGET" ] || return 0
    LC_ALL=C awk '
        NR == 1 { sub(/^\xEF\xBB\xBF/, "") }
        {
            line = $0
            if (line ~ /^[[:space:]]*#/) next
            eq = index(line, "=")
            if (eq == 0) next
            key = substr(line, 1, eq - 1)
            val = substr(line, eq + 1)
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", key)
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", val)
            if (key != "") printf "%s\t%s\n", key, val
        }
    ' "$TARGET"
}

mask_value() {
    local value="$1" kind="$2"
    if [ -z "$value" ]; then
        printf '(empty)'
        return
    fi
    case "$kind" in
        email)
            local local_part="${value%%@*}"
            local domain="${value#*@}"
            if [ "$local_part" != "$value" ] && [ ${#local_part} -gt 1 ]; then
                printf '%s***@%s' "${local_part:0:1}" "$domain"
            else
                printf '***'
            fi
            ;;
        url)
            printf '%s/...(%d chars)' "$(printf '%s' "$value" | sed -E 's#^(https?://[^/]+).*#\1#')" "${#value}"
            ;;
        *)
            local tail='****'
            if [ ${#value} -ge 4 ]; then
                tail="${value:$((${#value} - 4))}"
            fi
            printf '***%s (%d chars)' "$tail" "${#value}"
            ;;
    esac
}

classify() {
    local name="$1" required="$2" kind="$3"
    local value status=''

    if has_key "$name"; then
        value="$(value_of "$name")"
        if [ -z "$value" ]; then
            if [ "$required" = "1" ]; then status=EMPTY; else status=blank; fi
        elif printf '%s' "$value" | grep -qE '^<.*>$|^change-me$'; then
            status=PLACEHOLDER
        else
            case "$kind" in
                url)   printf '%s' "$value" | grep -qE '^https?://' || status=SUSPICIOUS ;;
                email) printf '%s' "$value" | grep -qE '^[^@]+@[^@]+\.[^@]+$' || status=SUSPICIOUS ;;
                key)   printf '%s' "$value" | grep -qE '^https?://' && status=SUSPICIOUS ;;
            esac
        fi
        [ -n "$status" ] || status=OK
    else
        value=''
        if [ "$required" = "1" ]; then status=MISSING; else status=absent; fi
    fi
    printf '%s' "$status"
}

cmd_init() {
    if [ -f "$TARGET" ]; then
        warn "VARIABLES.txt already exists at $TARGET"
        dim 'Not overwriting. Edit it directly, or move it aside first.'
        return 0
    fi

    mkdir -p "$(dirname "$TARGET")"
    # Single source of truth: the shared template. An inline copy here would
    # drift from templates/VARIABLES.example.txt.
    local template="$SCRIPT_DIR/../../templates/VARIABLES.example.txt"
    if [ -f "$template" ]; then
        cp "$template" "$TARGET"
    else
        cat > "$TARGET" <<'EOF'
# ---------------------------------------------------------------------------
# VARIABLES.txt - central configuration
# ---------------------------------------------------------------------------
# One KEY=value per line. No quotes. No spaces around '='. Blank values are
# treated as absent. Keep this file out of git and out of chat logs.
# Prefer REFRESH_TOKEN over ACCOUNT_PASSWORD.
# chmod 600 VARIABLES.txt
# ---------------------------------------------------------------------------

ACCOUNT_EMAIL=
ACCOUNT_PASSWORD=
REFRESH_TOKEN=

TMDB_API_KEY=
TVDB_API_KEY=
FANART_API_KEY=
MDBLIST_API_KEY=

INSTANCE_URL=
AIO_USER_UUID=

MANIFEST_PRIMARY=
MANIFEST_SECONDARY=

DEBRID_PROVIDER=
DEBRID_API_KEY=

KODI_WEB_URL=
KODI_WEB_USER=
KODI_WEB_PASS=
EOF
    fi

    chmod 600 "$TARGET" 2>/dev/null || true
    ok "Created $TARGET"
    dim 'Fill in the values, then run: ./variables.sh check'
}

cmd_check() {
    if [ ! -f "$TARGET" ]; then
        printf 'VARIABLES.txt not found at %s\n' "$TARGET" >&2
        dim 'Run: ./variables.sh init'
        return 1
    fi

    printf '\033[36mValidating %s\033[0m\n\n' "$TARGET"
    printf '%-24s %-12s %-26s %s\n' VARIABLE STATUS VALUE NOTE
    printf '%s\n' '--------------------------------------------------------------------------------------'

    local problems=0
    local name required kind note value status masked

    while IFS='|' read -r name required kind note; do
        [ -n "$name" ] || continue
        status="$(classify "$name" "$required" "$kind")"
        if has_key "$name"; then
            value="$(value_of "$name")"
            masked="$(mask_value "$value" "$kind")"
        else
            masked='-'
        fi
        printf '%-24s %-12s %-26s %s\n' "$name" "$status" "$masked" "$note"
        case "$status" in MISSING|EMPTY|PLACEHOLDER|SUSPICIOUS) problems=$((problems + 1)) ;; esac
    done <<< "$SCHEMA"

    # A key defined twice is almost always an accident, and the two entries can
    # hold different values. Say so rather than silently picking one.
    local dups
    dups="$(duplicate_keys)"
    if [ -n "$dups" ]; then
        printf '\n'
        warn 'Duplicate keys (the last occurrence wins):'
        printf '%s\n' "$dups" | sed 's/^/  /'
        problems=$((problems + 1))
    fi

    printf '\n'
    if [ "$problems" -eq 0 ]; then
        ok 'All present variables look valid.'
        return 0
    fi
    warn "$problems issue(s) need attention."
    return 1
}

cmd_show() {
    [ -f "$TARGET" ] || die "VARIABLES.txt not found at $TARGET"
    printf '\033[36mVariables in %s (values masked)\033[0m\n\n' "$TARGET"

    # Pull the key list once, de-duplicated, then resolve each type without
    # nested reads. A key defined twice must not print twice.
    local keys key value kind
    keys="$(all_keys | cut -f1 | awk '!seen[$0]++')"
    while IFS= read -r key; do
        [ -n "$key" ] || continue
        value="$(value_of "$key")"
        kind="$(printf '%s\n' "$SCHEMA" | awk -F'|' -v k="$key" '$1==k {print $3; exit}')"
        [ -n "$kind" ] || kind=secret
        printf '%-24s %s\n' "$key" "$(mask_value "$value" "$kind")"
    done <<< "$keys"
}

cmd_path() {
    printf '%s\n' "$TARGET"
    if [ -f "$TARGET" ]; then dim 'exists: yes'; else dim 'exists: no'; fi
}

cmd_used() {
    # Which variables does the POSIX code actually read? Mirrors the PowerShell
    # action: it reports honestly rather than pretending every key is consumed.
    local referenced="" n
    referenced="$(grep -rhoE '(get_variable|require_variable)[[:space:]]+"?[A-Z][A-Z0-9_]+' \
        "$SCRIPT_DIR"/*.sh 2>/dev/null \
        | sed -E 's/.*[[:space:]]"?//' | sort -u | tr '\n' ' ')"

    printf '%-27s %-9s %s\n' Variable 'In file' 'Consumed by scripts'
    printf '%s\n' '--------------------------- --------- ---------------------------'
    local orphans=0
    while IFS='|' read -r n _ _ _; do
        [ -n "$n" ] || continue
        local infile='no' used='no'
        has_key "$n" && infile='yes'
        case " $referenced " in *" $n "*) used='yes' ;; esac
        printf '%-27s %-9s %s\n' "$n" "$infile" "$used"
        if [ "$infile" = 'yes' ] && [ "$used" = 'no' ]; then orphans=$((orphans + 1)); fi
    done <<< "$SCHEMA"

    printf '\n'
    if [ "$orphans" -gt 0 ]; then
        warn "$orphans variable(s) set but read by nothing."
        dim 'Either wire them up, or delete them so the file stops implying support.'
    else
        ok 'Every variable in the file is read by something.'
    fi
}

# --- consumer interface ---------------------------------------------------
# Sourced by other POSIX scripts:
#   . "$SCRIPT_DIR/variables.sh" --source
# then:
#   get_variable TMDB_API_KEY        # value, or empty
#   require_variable TMDB_API_KEY    # value, or die
#
# Values are returned on stdout and are never logged here. Callers must not
# echo them; use mask_value for anything user-visible.

get_variable() {
    [ $# -ge 1 ] || die "usage: get_variable <NAME>"
    value_of "$1"
}

require_variable() {
    local name="$1" v
    v="$(value_of "$name")"
    if [ -z "$v" ]; then
        die "$name is required but missing or blank in $TARGET"
    fi
    printf '%s' "$v"
}

main() {
    case "${1:-check}" in
        init)    cmd_init ;;
        check)   cmd_check ;;
        show)    cmd_show ;;
        used)    cmd_used ;;
        path)    cmd_path ;;
        --source)
            # Sourced mode: define nothing else, just expose the functions.
            ;;
        *)       die "unknown action: ${1:-} (init|check|show|used|path)" ;;
    esac
}

main "$@"
