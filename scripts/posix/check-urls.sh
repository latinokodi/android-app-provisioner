#!/usr/bin/env bash
# check-urls.sh — Audit every pinned URL in the registry.
#
# Reports, per entry:
#   ok        reachable, hash not re-checked
#   verified  reachable, downloaded, hash matches the registry
#   nohash    reachable, but no hash recorded yet
#   drifted   reachable, but the bytes no longer match the recorded hash
#   dead      not reachable — the resolver will fall back to the vendor recipe
#
# Usage:
#   ./check-urls.sh                  # reachability only, fast
#   ./check-urls.sh --verify-hash    # download everything and compare (slow)
#   ./check-urls.sh --abi x86_64     # limit to one ABI
#   ./check-urls.sh --app couch-tv   # limit to one app
#
# Env:
#   TIMEOUT   per-request timeout in seconds (default 25)
#
# Read-only: never writes the registry. Exits 1 if anything needs attention.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REGISTRY="$SCRIPT_DIR/../../reference/registry/apps.yaml"
TIMEOUT="${TIMEOUT:-25}"

die() { printf 'error: %s\n' "$*" >&2; exit 1; }
ok() { printf '\033[32m%s\033[0m\n' "$*"; }
warn() { printf '\033[33m%s\033[0m\n' "$*"; }
dim() { printf '\033[2m%s\033[0m\n' "$*"; }
err() { printf '\033[31m%s\033[0m\n' "$*"; }

[ -f "$REGISTRY" ] || die "registry not found: $REGISTRY"
command -v curl >/dev/null 2>&1 || die "curl is required"

VERIFY_HASH=0
FILTER_ABI=""
FILTER_APP=""
while [ $# -gt 0 ]; do
    case "$1" in
        --verify-hash) VERIFY_HASH=1; shift ;;
        --abi)         FILTER_ABI="${2:-}"; shift 2 ;;
        --app)         FILTER_APP="${2:-}"; shift 2 ;;
        -h|--help)     sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *)             die "unknown argument: $1" ;;
    esac
done

sink() { case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) printf 'NUL';; *) printf '/dev/null';; esac; }

sha_of() {
    if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{print $1}'
    elif command -v shasum >/dev/null 2>&1; then shasum -a 256 "$1" | awk '{print $1}'
    else printf 'unavailable'; fi
}

# Same registry reader as resolve-app.sh — deliberately duplicated so each script
# stands alone, and deliberately minimal: it understands only this file's shape.
read_urls() {
    awk '
        /^[[:space:]]*#/ { next }
        /^  - id: /      { app=$3; gsub(/["\x27]/,"",app); inurls=0; next }
        /^    urls:[[:space:]]*$/ { inurls=1; next }
        /^    [a-zA-Z0-9_]+:/ && !/^      / { inurls=0 }
        inurls && /^      [A-Za-z0-9_.-]+:[[:space:]]*$/ { abi=$1; sub(/:$/,"",abi); next }
        inurls && /^        [a-zA-Z0-9_]+:/ {
            line=$0; sub(/^        /,"",line)
            f=line; sub(/:.*/,"",f)
            v=line; sub(/^[^:]*:[[:space:]]*/,"",v)
            gsub(/^"|"$/,"",v)
            # A null url means the vendor does not publish that ABI at all — not a
            # dead link. Reporting it as dead would be noise in every audit.
            if (v == "null") v=""
            if (f=="url" && v!="") printf "%s\t%s\t%s\n", app, abi, v
            next
        }
    ' "$REGISTRY"
}

rows="$(read_urls)"
[ -n "$rows" ] || die "no urls found in $REGISTRY"

total=0; n_ok=0; n_verified=0; n_nohash=0; n_dead=0; n_drift=0
needs=""

while IFS=$'\t' read -r app abi url; do
    [ -n "$app" ] || continue
    [ -n "$url" ] || continue
    if [ -n "$FILTER_ABI" ] && [ "$abi" != "$FILTER_ABI" ]; then continue; fi
    if [ -n "$FILTER_APP" ] && [ "$app" != "$FILTER_APP" ]; then continue; fi

    total=$((total + 1))
    recorded="$(grep -A6 -- "      $abi:" "$REGISTRY" >/dev/null 2>&1; true)"
    # Pull this entry's recorded hash by locating the app block, the abi key, then
    # the sha256 line inside it.
    recorded="$(awk -v a="$app" -v b="$abi" '
        /^  - id: / { cur=$3; gsub(/["\x27]/,"",cur); inblk=(cur==a); next }
        !inblk { next }
        $0 ~ "^      " b ":[[:space:]]*$" { inabi=1; next }
        inabi && /^      [A-Za-z0-9_.-]+:[[:space:]]*$/ { inabi=0 }
        inabi && /^        sha256:/ {
            v=$0; sub(/^[[:space:]]*sha256:[[:space:]]*/,"",v); gsub(/"/,"",v)
            if (v!="null") print v
            exit
        }
    ' "$REGISTRY")"

    code="$(curl -sIL --max-time "$TIMEOUT" -o "$(sink)" -w '%{http_code}' "$url" 2>/dev/null || true)"

    status=""
    case "$code" in
        2??)
            if [ "$VERIFY_HASH" = "1" ] && [ -n "$recorded" ]; then
                tmp="$(mktemp)"
                if curl -sL --fail --max-time 600 -o "$tmp" "$url" 2>/dev/null; then
                    actual="$(sha_of "$tmp")"
                    if [ "$(printf '%s' "$actual" | tr 'A-Z' 'a-z')" = "$(printf '%s' "$recorded" | tr 'A-Z' 'a-z')" ]; then
                        status=verified; n_verified=$((n_verified+1))
                    else
                        status=drifted; n_drift=$((n_drift+1))
                        needs="${needs}drifted|$app|$abi|$recorded|$actual\n"
                    fi
                else
                    status=dead; n_dead=$((n_dead+1))
                    needs="${needs}dead|$app|$abi|$code||\n"
                fi
                rm -f "$tmp"
            elif [ -n "$recorded" ]; then
                status=ok; n_ok=$((n_ok+1))
            else
                status=nohash; n_nohash=$((n_nohash+1))
                needs="${needs}nohash|$app|$abi|||\n"
            fi
            ;;
        *)
            status=dead; n_dead=$((n_dead+1))
            needs="${needs}dead|$app|$abi|$code||\n"
            ;;
    esac

    case "$status" in
        verified|ok) printf '\033[32m%-18s %-12s %-4s %s\033[0m\n' "$app" "$abi" "$code" "$status" ;;
        nohash)      printf '\033[33m%-18s %-12s %-4s %s\033[0m\n' "$app" "$abi" "$code" "$status" ;;
        *)           printf '\033[31m%-18s %-12s %-4s %s\033[0m\n' "$app" "$abi" "$code" "$status" ;;
    esac
done <<EOF
$rows
EOF

printf '\n'
printf 'Checked %d URL(s): %d ok, %d verified, %d nohash, %d dead, %d drifted\n' \
    "$total" "$n_ok" "$n_verified" "$n_nohash" "$n_dead" "$n_drift"

[ -n "$needs" ] || { ok 'Every pinned URL is reachable and consistent with the registry.'; exit 0; }

printf '\n'
warn 'Needs attention:'
printf "$needs" | {
    while IFS='|' read -r kind app abi a b; do
        [ -n "$kind" ] || continue
        case "$kind" in
            dead)
                err   "  $app/$abi: URL is dead (HTTP $a)."
                dim   "    The resolver will fall back to the vendor recipe, so runs still work —"
                dim   "    but update the pin in reference/registry/apps.yaml."
                ;;
            drifted)
                err   "  $app/$abi: hash drifted — the vendor re-cut this release."
                dim   "    recorded: $a"
                dim   "    actual  : $b"
                dim   "    Confirm with apk-verify, then update hash and sizeMB."
                ;;
            nohash)
                warn  "  $app/$abi: no hash recorded."
                dim   "    Run with --verify-hash on a known-good download and paste the value in."
                ;;
        esac
    done
}
exit 1
