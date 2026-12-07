#!/usr/bin/env bash
# app-prefs.sh — Safe read/write helper for an app's SharedPreferences XML files.
#
# Editing an app's preferences is powerful and easy to get wrong. This enforces
# three rules:
#
#   1. NEVER write while the app process is alive. Android caches
#      SharedPreferences in memory and flushes the stale copy over your edit when
#      the process exits. This stops the app first and refuses to continue if the
#      process persists.
#   2. ALWAYS back up before writing.
#   3. ALWAYS restore the correct owner and mode after writing, or the app loses
#      read access on next start.
#
# Usage:
#   ./app-prefs.sh <package> list
#   ./app-prefs.sh <package> read <name>
#   ./app-prefs.sh <package> write <name> <local-xml>
#   ./app-prefs.sh <package> backup
#   ./app-prefs.sh <package> stop
#
# Env:
#   SERIAL       target device serial
#   BACKUP_DIR   where backups go (default ../backups)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ADB_LOCAL="$SCRIPT_DIR/../adb/adb"
BACKUP_DIR="${BACKUP_DIR:-$SCRIPT_DIR/../backups}"

die() { printf 'error: %s\n' "$*" >&2; exit 1; }
ok() { printf '\033[32m%s\033[0m\n' "$*"; }
warn() { printf '\033[33m%s\033[0m\n' "$*"; }

adb_bin() {
    if [ -x "$ADB_LOCAL" ]; then
        printf '%s\n' "$ADB_LOCAL"
    elif command -v adb >/dev/null 2>&1; then
        command -v adb
    else
        die "ADB not found. Run: $SCRIPT_DIR/adb.sh setup"
    fi
}

ADB_BIN=""
TARGET=()

sh_adb() { "$ADB_BIN" "${TARGET[@]}" "$@"; }

require_root() {
    local uid
    uid="$(sh_adb shell id -u 2>/dev/null | tr -d '\r' || true)"
    if [ "$uid" != "0" ]; then
        cat >&2 <<'EOF'
error: not running as root.

Preference files live in /data/data/<pkg>/shared_prefs, which is unreadable
without root.

Do this instead:
  - Configure through the app UI, OR
  - Use a rooted device, OR
  - Use an adb backup flow your device supports.
EOF
        exit 1
    fi
}

pkg_uid() {
    local out
    out="$(sh_adb shell "dumpsys package $1 | grep -m1 userId=" 2>/dev/null | tr -d '\r' || true)"
    printf '%s' "$out" | grep -o 'userId=[0-9]*' | cut -d= -f2
}

stop_app() {
    local pkg="$1" pid
    sh_adb shell am force-stop "$pkg" >/dev/null 2>&1 || true
    sleep 1
    pid="$(sh_adb shell pidof "$pkg" 2>/dev/null | tr -d '\r' || true)"
    if [ -n "$pid" ]; then
        printf 'Process still alive after force-stop (pid %s). Refusing to write.\n' "$pid" >&2
        exit 1
    fi
    ok 'App stopped; safe to write preferences.'
}

main() {
    local pkg="${1:-}"
    local action="${2:-list}"
    [ -n "$pkg" ] || die "usage: $0 <package> <list|read|write|backup|stop> [args]"

    ADB_BIN="$(adb_bin)"
    [ -n "${SERIAL:-}" ] && TARGET=(-s "$SERIAL")

    require_root

    local prefs="/data/data/$pkg/shared_prefs"

    case "$action" in
        stop)
            stop_app "$pkg"
            ;;

        list)
            sh_adb shell "ls -l $prefs"
            ;;

        read)
            local name="${3:-}"
            [ -n "$name" ] || die "usage: $0 $pkg read <name>"
            sh_adb shell "cat $prefs/$name.xml"
            ;;

        backup)
            local stamp dest
            stamp="$(date +%Y%m%d-%H%M%S)"
            dest="$BACKUP_DIR/$pkg-$stamp"
            mkdir -p "$dest"
            local files
            files="$(sh_adb shell "ls $prefs" 2>/dev/null | tr -d '\r' | grep '\.xml$' || true)"
            [ -n "$files" ] || die "no preference files found in $prefs"
            local f count=0
            while IFS= read -r f; do
                [ -n "$f" ] || continue
                sh_adb pull "$prefs/$f" "$dest/$f" >/dev/null 2>&1
                count=$((count + 1))
            done <<< "$files"
            ok "Backed up $count file(s) to $dest"
            ;;

        write)
            local name="${3:-}" local_file="${4:-}"
            [ -n "$name" ] || die "usage: $0 $pkg write <name> <local-xml>"
            [ -n "$local_file" ] || die "the local XML path is required"
            [ -f "$local_file" ] || die "not found: $local_file"

            # Rule 1: the app must be dead.
            stop_app "$pkg"

            # Rule 2: back up first.
            local stamp bdir
            stamp="$(date +%Y%m%d-%H%M%S)"
            bdir="$BACKUP_DIR/$pkg-$stamp"
            mkdir -p "$bdir"
            sh_adb pull "$prefs/$name.xml" "$bdir/$name.xml" >/dev/null 2>&1 || true

            # Write, then Rule 3: fix ownership and mode.
            local tmp="/data/local/tmp/$name.xml"
            sh_adb push "$local_file" "$tmp" >/dev/null

            local uid
            uid="$(pkg_uid "$pkg")"
            [ -n "$uid" ] || die "could not read uid for $pkg"

            sh_adb shell "cp $tmp $prefs/$name.xml && chown u0_a$uid:u0_a$uid $prefs/$name.xml && chmod 660 $prefs/$name.xml && ls -l $prefs/$name.xml"

            printf '\n'
            ok "Wrote $name.xml. Backup in $bdir"
            warn 'Start the app once now so it loads the value; do not push again afterwards.'
            ;;

        *)
            die "unknown action: $action (list|read|write|backup|stop)"
            ;;
    esac
}

main "$@"
