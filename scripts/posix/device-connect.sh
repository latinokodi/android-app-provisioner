#!/usr/bin/env bash
# device-connect.sh — Connect to a real TV device over network ADB, or pair a
# wireless-debugging device. Emulator support is opt-in.
#
# Most users are on Fire TV, Android TV, Google TV, a TV box, or an Android smart
# TV. Those are reached over the LAN on port 5555, never at 127.0.0.1.
#
# Usage:
#   ./device-connect.sh <ip>                     connect on port 5555
#   ./device-connect.sh <ip> <port>              connect on a specific port
#   ./device-connect.sh --discover               list devices advertising ADB
#   ./device-connect.sh --pair <ip> <port>       pair a wireless-debugging device
#   ./device-connect.sh --emulator <port>        local emulator (opt-in)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ADB_SH="$SCRIPT_DIR/adb.sh"
ADB_LOCAL="$SCRIPT_DIR/../adb/adb"

die() { printf 'error: %s\n' "$*" >&2; exit 1; }
info() { printf '%s\n' "$*"; }
ok() { printf '\033[32m%s\033[0m\n' "$*"; }
warn() { printf '\033[33m%s\033[0m\n' "$*"; }
dim() { printf '\033[2m%s\033[0m\n' "$*"; }

adb_bin() {
    if [ -x "$ADB_LOCAL" ]; then
        printf '%s\n' "$ADB_LOCAL"
    elif command -v adb >/dev/null 2>&1; then
        command -v adb
    else
        die "ADB not found. Run: $ADB_SH setup"
    fi
}

show_state() {
    local serial="$1" adb line
    adb="$(adb_bin)"
    line="$("$adb" devices | awk -v s="$serial" '$1==s {print}')"

    if [ -z "$line" ]; then
        printf '  state: not listed\n' >&2
        dim '  -> device may be asleep, on another subnet, or AP isolation is on'
        dim '  -> confirm ADB debugging is still enabled on the device'
        return 1
    fi
    case "$line" in
        *unauthorized*)
            warn '  state: unauthorized'
            dim '  -> a prompt is waiting ON THE TV: "Allow USB debugging?"'
            dim '  -> tick "Always allow from this computer", then press Allow'
            dim '  -> if no prompt appears, revoke authorisations on the device'
            return 1
            ;;
        *offline*)
            warn '  state: offline'
            dim '  -> stale server handle; restarting adb server'
            "$adb" kill-server >/dev/null 2>&1 || true
            sleep 1
            "$adb" start-server >/dev/null 2>&1 || true
            "$adb" connect "$serial" >/dev/null 2>&1 || true
            show_state "$serial"
            return $?
            ;;
    esac

    ok '  state: device (ready)'
    local model abi
    model="$("$adb" -s "$serial" shell getprop ro.product.model 2>/dev/null | tr -d '\r')"
    abi="$("$adb" -s "$serial" shell getprop ro.product.cpu.abilist 2>/dev/null | tr -d '\r')"
    [ -n "$model" ] && dim "  model: $model"
    [ -n "$abi" ] && dim "  abi  : $abi"
    dim '  -> confirm this matches the device you expect'
    return 0
}

do_discover() {
    local adb
    adb="$(adb_bin)"
    "$adb" start-server >/dev/null 2>&1 || true
    info 'Looking for devices advertising ADB over the network...'
    local out
    out="$("$adb" mdns services 2>&1 || true)"
    if printf '%s' "$out" | grep -q '_adb'; then
        printf '%s\n' "$out"
        dim 'Connect with: ./device-connect.sh <ip>'
    else
        warn 'No advertising devices found.'
        cat <<'EOF'

This is normal for FireOS and many TV boxes, which do not advertise over mDNS.

Get the address from the device itself:
  Fire TV      : Settings > My TV > About > Network
  Google TV    : Settings > Network & Internet > <your network> > IP address
  Android TV   : Settings > Network & Internet
  TV box       : Settings > Network, or your router's client list
EOF
    fi
}

do_pair() {
    local ip="$1" port="$2" code adb out
    [ -n "$ip" ] || die "usage: $0 --pair <ip> <pairing-port>"
    [ -n "$port" ] || die "the pairing port is required (shown on the TV)"
    adb="$(adb_bin)"

    if [ -n "${PAIR_CODE:-}" ]; then
        code="$PAIR_CODE"
    else
        printf 'Enter the 6-digit pairing code shown on the device: '
        read -r code
    fi

    info "Pairing $ip:$port ..."
    out="$("$adb" pair "$ip:$port" "$code" 2>&1 || true)"
    printf '%s\n' "$out"
    if ! printf '%s' "$out" | grep -q 'Successfully paired'; then
        warn 'Pairing failed. The code expires in about two minutes; retry with a fresh one.'
        exit 1
    fi
    warn "Now connect on the OTHER port shown on the same screen (not $port)."
    dim "  ./device-connect.sh $ip <connect-port>"
}

do_connect() {
    local ip="$1" port="${2:-5555}" adb serial out
    [ -n "$ip" ] || die "usage: $0 <ip> [port]"
    adb="$(adb_bin)"
    serial="$ip:$port"

    info "Connecting to $serial ..."
    out="$("$adb" connect "$serial" 2>&1 || true)"
    printf '%s\n' "$out"

    if printf '%s' "$out" | grep -qiE 'cannot connect|refused|timed out|No route'; then
        cat <<'EOF'

Unable to reach the device. Check, in this order:

  1. ADB debugging is ON in the device's developer options
  2. The device is awake (not sleeping)
  3. The address is correct and the device is on the same subnet
  4. Your router is not isolating wireless clients (AP isolation / guest network)
  5. A host firewall allows outbound TCP 5555
EOF
        exit 1
    fi

    printf '\n'
    show_state "$serial" || exit 1
    printf '\n'
    ok "Ready. Use SERIAL=$serial with the other scripts."
}

main() {
    case "${1:-}" in
        --discover) do_discover ;;
        --pair)     do_pair "${2:-}" "${3:-}" ;;
        --emulator)
            local port="${2:-}"
            [ -n "$port" ] || die "usage: $0 --emulator <port>"
            warn "Connecting to local emulator 127.0.0.1:$port"
            local adb; adb="$(adb_bin)"
            "$adb" connect "127.0.0.1:$port" >/dev/null 2>&1 || true
            show_state "127.0.0.1:$port" || exit 1
            ;;
        '')  die "usage: $0 <ip> [port] | --discover | --pair <ip> <port> | --emulator <port>" ;;
        *)   do_connect "$@" ;;
    esac
}

main "$@"
