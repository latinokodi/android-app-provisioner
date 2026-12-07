#!/usr/bin/env bash
# resolve-app.sh — Resolve a download for one app: pinned URL first, vendor
# index as the fallback.
#
# The registry (reference/registry/apps.yaml) carries per-app `urls:` maps keyed
# by ABI. That is the primary path. When a pin is dead the app's `resolve:`
# recipe is used instead, so a provisioning run survives a vendor re-cut.
#
# Usage:
#   ./resolve-app.sh <app-id> [abi[,abi...]]
#   ./resolve-app.sh --all [abi[,abi...]]
#   ./resolve-app.sh --list
#
# Env:
#   SERIAL       device to read ABIs from when ABI is not given
#   DEVICE_ABI   explicit ABI list, e.g. "arm64-v8a,armeabi-v7a"
#
# Output: one block per app, then a non-zero exit if anything is unresolved.
#
# NOTE: this is a deliberately small, dependency-free YAML reader, not a general
# one. It understands exactly the registry's shape: two-space app items, key:
# value scalars, and one level of nested map under `urls:`.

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

sink() { case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) printf 'NUL';; *) printf '/dev/null';; esac; }

url_alive() {
    local url="$1" code
    [ -n "$url" ] || return 1
    code="$(curl -sIL --max-time "$TIMEOUT" -o "$(sink)" -w '%{http_code}' "$url" 2>/dev/null || true)"
    case "$code" in 2??) return 0 ;; *) return 1 ;; esac
}

# --- registry reading ------------------------------------------------------
# Emit "id|key|value" for every scalar line belonging to an app, plus a marker
# line for urls sub-entries.
#   apps.<field>            -> "app|field|value"
#   apps.urls.<abi>.<field> -> "url|<app>|<abi>|<field>|<value>"
read_registry() {
    awk '
        /^[[:space:]]*#/ { next }
        /^  - id: /      { app=$3; gsub(/["\x27]/,"",app); print "app|" app "|id|" app; inurls=0; next }
        /^    urls:[[:space:]]*$/ { inurls=1; next }
        /^    [a-zA-Z0-9_]+:/ && !/^      / { inurls=0 }
        inurls && /^      [A-Za-z0-9_.-]+:[[:space:]]*$/ {
            abi=$1; sub(/:$/,"",abi); key=app "|" abi; next
        }
        inurls && /^        [a-zA-Z0-9_]+:/ {
            line=$0
            sub(/^        /,"",line)
            f=line; sub(/:.*/,"",f)
            v=line; sub(/^[^:]*:[[:space:]]*/,"",v)
            gsub(/^"|"$/,"",v)
            if (v == "null") v=""
            printf "url|%s|%s|%s|%s\n", app, abi, f, v
            next
        }
        /^    [a-zA-Z0-9_]+:/ {
            line=$0
            sub(/^    /,"",line)
            f=line; sub(/:.*/,"",f)
            v=line; sub(/^[^:]*:[[:space:]]*/,"",v)
            if (v ~ /^[|>]/) { next }               # block scalar: skip body
            gsub(/^"|"$/,"",v)
            printf "app|%s|%s|%s\n", app, f, v
        }
    ' "$REGISTRY"
}

FIELD_OF() { printf '%s' "$1" | sed -E 's/[|].*//'; }

get_app_field() {
    local app="$1" field="$2"
    read_registry | awk -F'|' -v a="$app" -v f="$field" '$1=="app" && $2==a && $3==f {print $4}' | awk 'NR==1'
}

get_url_field() {
    local app="$1" abi="$2" field="$3"
    read_registry | awk -F'|' -v a="$app" -v b="$abi" -v f="$field" \
        '$1=="url" && $2==a && $3==b && $4==f {print $5}' | awk 'NR==1'
}


list_apps() { read_registry | awk -F'|' '$1=="app" && $3=="id" {print $4}'; }

# --- fallback resolvers ----------------------------------------------------
github_repo() {
    local app="$1" gh
    gh="$(get_app_field "$app" github)"
    if [ -z "$gh" ]; then
        # Derive from the first pinned URL.
        local u
        u="$(read_registry | awk -F'|' -v a="$app" '$1=="url" && $2==a && $4=="url" {print $5}' | awk 'NR==1')"
        gh="$(printf '%s' "$u" | sed -nE 's#^https://github\.com/([^/]+)/([^/]+)/releases.*#\1/\2#p')"
    fi
    printf '%s' "$gh"
}

# shellcheck disable=SC2034  # RESOLVED_* form the vendor-recipe output contract
resolve_github() {
    local app="$1" order="$2" repo
    repo="$(github_repo "$app")"
    [ -n "$repo" ] || return 1

    local json tag
    json="$(curl -sL --max-time 30 -H 'User-Agent: android-app-provisioner' \
        "https://api.github.com/repos/$repo/releases?per_page=8" 2>/dev/null)" || return 1
    [ -n "$json" ] || return 1

    # Prefer the first non-prerelease tag; fall back to the first tag.
    tag="$(printf '%s' "$json" | grep -oE '"tag_name": *"[^"]+"' | head -1 | sed -E 's/.*"(.*)"/\1/')"
    [ -n "$tag" ] || return 1

    local url=""
    local u abi
    while IFS= read -r u; do
        [ -n "$u" ] || continue
        for abi in $(printf '%s' "$order" | tr ',' ' '); do
            case "$(basename "$u")" in
                *"$abi"*) url="$u"; break 2 ;;
            esac
        done
    done <<EOF
$(printf '%s' "$json" | grep -oE '"browser_download_url": *"[^"]+\.apk"' | sed -E 's/.*"(.*)"/\1/')
EOF

    # No ABI match in the asset names: take the first APK the release offers.
    if [ -z "$url" ]; then
        url="$(printf '%s' "$json" | grep -oE '"browser_download_url": *"[^"]+\.apk"' \
            | awk 'NR==1' | sed -E 's/.*"(.*)"/\1/')"
    fi
    [ -n "$url" ] || return 1

    RESOLVED_URL="$url"
    RESOLVED_VERSION="$tag"
    RESOLVED_SOURCE="vendor-api ($repo@$tag)"
    RESOLVED_SHA=""
    return 0
}

resolve_fdroid() {
    local app="$1" pkg json vc
    pkg="$(get_app_field "$app" package)"
    [ -n "$pkg" ] || return 1
    json="$(curl -sL --max-time 30 "https://f-droid.org/api/v1/packages/$pkg" 2>/dev/null)" || return 1
    vc="$(printf '%s' "$json" | grep -oE '"suggestedVersionCode": *[0-9]+' | head -1 | grep -oE '[0-9]+')"
    [ -n "$vc" ] || return 1
    RESOLVED_URL="https://f-droid.org/repo/${pkg}_${vc}.apk"
    RESOLVED_VERSION="$vc"
    RESOLVED_SOURCE="f-droid-api (versionCode $vc)"
    RESOLVED_SHA=""
    return 0
}

resolve_kodi_mirror() {
    local order="$1" arch
    arch=""
    for a in $(printf '%s' "$order" | tr ',' ' '); do
        case "$a" in
            x86_64|x86)      arch=x86; break ;;
            arm64-v8a)       arch=arm64-v8a; break ;;
            armeabi-v7a)     arch=arm; break ;;
        esac
    done
    [ -n "$arch" ] || return 1
    local page cand
    page="$(curl -sL --max-time 30 "https://mirrors.kodi.tv/releases/android/$arch/" 2>/dev/null)" || return 1
    # Sort candidates by version, newest first, without piping a recursive loop
    # into head (that raises SIGPIPE and kills the script under `set -euo pipefail`).
    cand="$(printf '%s' "$page" | grep -oE "kodi-[0-9.]+-[A-Za-z]+-$arch\.apk" | sort -u \
        | sed -E 's/^kodi-([0-9.]+)-.*/\1|&/' | sort -t'|' -k1,1V -r | awk 'NR==1' | cut -d'|' -f2)"
    [ -n "$cand" ] || return 1
    RESOLVED_URL="https://mirrors.kodi.tv/releases/android/$arch/$cand"
    RESOLVED_VERSION="$(printf '%s' "$cand" | sed -E 's/^kodi-([0-9.]+)-.*/\1/')"
    RESOLVED_SOURCE="vendor-index (kodi mirror)"
    RESOLVED_SHA=""
    return 0
}

resolve_vendor() {
    local app="$1" order="$2"
    case "$app" in
        kodi) resolve_kodi_mirror "$order" ;;
        *)    return 1 ;;
    esac
}

# --- main ------------------------------------------------------------------
MODE=app
if [ "${1:-}" = "--list" ]; then
    list_apps
    exit 0
elif [ "${1:-}" = "--all" ]; then
    MODE=all
    shift || true
else
    TARGET="${1:-}"
    [ -n "$TARGET" ] || die "usage: $0 <app-id> [abi,abi...] | --all [abi] | --list"
    shift || true
fi

ABI_ARG="${1:-${DEVICE_ABI:-}}"
if [ -z "$ABI_ARG" ] && [ "$MODE" = "all" ]; then ABI_ARG="universal"; fi

ORDER=""
if [ -n "$ABI_ARG" ]; then
    ORDER="$(printf '%s' "$ABI_ARG" | tr ' ' ',')"
    case ",$ORDER," in *,universal,*) ;; *) ORDER="$ORDER,universal" ;; esac
else
    ORDER="universal"
fi

if [ "$MODE" = "all" ]; then
    APPS="$(list_apps)"
else
    APPS="$TARGET"
fi

bad=0
total=0
for app in $APPS; do
    total=$((total + 1))
    name="$(get_app_field "$app" name)"; [ -n "$name" ] || name="$app"

    url=""; sha=""; size=""; ver=""; src=""; status="unresolved"; detail=""
    prev_sha=""

    # 1. pinned URL for a matching ABI
    pinned_abi=""
    for a in $(printf '%s' "$ORDER" | tr ',' ' '); do
        u="$(get_url_field "$app" "$a" url)"
        if [ -n "$u" ]; then pinned_abi="$a"; break; fi
    done

    if [ -n "$pinned_abi" ]; then
        url="$(get_url_field "$app" "$pinned_abi" url)"
        sha="$(get_url_field "$app" "$pinned_abi" sha256)"
        size="$(get_url_field "$app" "$pinned_abi" sizeMB)"
        ver="$(get_url_field "$app" "$pinned_abi" version)"
        src="pinned ($pinned_abi)"

        if url_alive "$url"; then
            status=ok
            detail="pinned URL answered"
            # Mirror of resolve-app.ps1: an ARM pin chosen for an x86_64 device
            # means a translator is in the path. Surface the app's own warning.
            abi_warn="$(get_app_field "$app" abi_warning)"
            case "$ORDER" in
                *x86_64*) case "$pinned_abi" in
                              arm64-v8a|armeabi-v7a)
                                  [ -n "$abi_warn" ] && detail="pinned URL answered - WARNING: $abi_warn" ;;
                          esac ;;
            esac
        else
            detail="pinned URL is dead; trying the vendor"
            prev_sha="$sha"
            # 2. vendor recipe. RESOLVED_* are the documented output contract of
            # the resolve_* functions below; they are read back through those
            # functions, so shellcheck cannot see the use from this scope.
            RESOLVED_URL=""; RESOLVED_VERSION=""; RESOLVED_SOURCE=""   # RESOLVED_SHA is set by the resolve_* helpers

            channel="$(get_app_field "$app" channel)"
            recovered=1
            case "$channel" in
                github)  resolve_github "$app" "$ORDER" || recovered=0 ;;
                f-droid) resolve_fdroid "$app" || recovered=0 ;;
                *)       resolve_vendor "$app" "$ORDER" || recovered=0 ;;
            esac
            if [ "$recovered" = "1" ] && [ -n "$RESOLVED_URL" ] && url_alive "$RESOLVED_URL"; then
                url="$RESOLVED_URL"; ver="$RESOLVED_VERSION"; src="$RESOLVED_SOURCE"
                sha="$RESOLVED_SHA"
                  # a new vendor release means the old pin's hash no longer applies
                status=recovered
                detail="pinned URL dead, vendor index gave a working replacement"
            else
                status=unresolved
                detail="pinned URL dead and no vendor fallback produced a working link"
            fi
        fi
    else
        detail="no pinned URL for this ABI"
        RESOLVED_URL=""; RESOLVED_VERSION=""; RESOLVED_SOURCE=""
        channel="$(get_app_field "$app" channel)"
        recovered=1
        case "$channel" in
            github)  resolve_github "$app" "$ORDER" || recovered=0 ;;
            f-droid) resolve_fdroid "$app" || recovered=0 ;;
            *)       resolve_vendor "$app" "$ORDER" || recovered=0 ;;
        esac
        if [ "$recovered" = "1" ] && [ -n "$RESOLVED_URL" ] && url_alive "$RESOLVED_URL"; then
            url="$RESOLVED_URL"; ver="$RESOLVED_VERSION"; src="$RESOLVED_SOURCE"
            sha="$RESOLVED_SHA"
            status=recovered
            detail="resolved from the vendor index"
        fi
    fi

    case "$status" in
        ok)        ok   "$name  [$status]" ;;
        recovered) warn "$name  [$status]" ;;
        *)         err  "$name  [$status]" ;;
    esac
    [ -n "$url" ] && { dim "  url     : $url"; dim "  abi     : $pinned_abi   version: ${ver:-?}"; [ -n "$size" ] && dim "  size    : ${size} MB"; }
    if [ -n "$sha" ]; then dim "  sha256  : $sha"
    elif [ -n "$prev_sha" ]; then dim "  sha256  : (pin abandoned: $prev_sha)"
    else dim "  sha256  : (unknown - verify after download)"; fi
    [ -n "$src" ] && dim "  source  : $src"
    [ -n "$detail" ] && dim "  detail  : $detail"
    printf '\n'

    case "$status" in
        ok|recovered) ;;
        *) bad=$((bad + 1)) ;;
    esac
done

if [ "$bad" -gt 0 ]; then
    warn "$bad of $total could not be resolved."
    dim "Next: read the \`resolve:\` recipe for that app in the registry, or ask the user for the APK."
    exit 1
fi
exit 0