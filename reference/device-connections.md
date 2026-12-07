# Device Connections

The default target is a **living-room Android device reached over the LAN**. USB is
the exception; emulators are opt-in.

## Standard: network ADB on port 5555

| Device family | Port | Notes |
|---|---|---|
| Amazon Fire TV / Firestick / Cube | `5555` | Confirm ADB Debugging is still ON after updates |
| Android TV (Sony, TCL, Hisense, Philips, Sharp) | `5555` | Some sets need "Network debugging" too |
| Google TV (Chromecast, Shield, Walmart onn.) | `5555` | Android 11+ may use wireless debugging instead |
| Generic Android TV box | `5555` | Some vendors use `5556` |
| Android phone / tablet (wireless debugging) | dynamic | Pairing port and connect port differ |

```powershell
.\scripts\device-connect.ps1 -HostAddress 192.168.1.42
```

## Finding the device address

The device itself is the most reliable source, and it avoids scanning the user's
network.

| Device | Path |
|---|---|
| Fire TV | Settings → My Fire TV → About → Network |
| Google TV | Settings → Network & Internet → *your network* → IP address |
| Android TV | Settings → Network & Internet → *your network* |
| TV box (varies) | Settings → Network, or the router's DHCP client list |
| Phone | Settings → About phone → Status → IP address |

## mDNS discovery

Some devices advertise themselves. Try it before asking for an address:

```powershell
.\scripts\device-connect.ps1 -Discover
```

Expect **no results on FireOS** — Amazon does not advertise. Absence is not a fault.

## Android 11+ wireless debugging

Two ports, and mixing them up is the usual failure:

1. Developer options → **Wireless debugging** → ON
2. **Pair device with pairing code** → note `IP:<pairPort>` and the 6-digit code
3. Pair:

```powershell
.\scripts\device-connect.ps1 -Pair -HostAddress 192.168.1.50 -PairPort 41234
```

4. Then connect using the **separate** `IP:<connectPort>` shown on the wireless
   debugging screen — **not** the pairing port.

## Emulators (only when the user says so)

Never apply these defaults to hardware. `127.0.0.1` never points at a TV.

| Emulator | Default ADB port |
|---|---|
| Android Studio AVD | `5555` |
| Genymotion | `5555` |
| BlueStacks 5 | `5555` |
| LDPlayer | `5555` (some builds `5557`) |
| NoxPlayer | `62001`, then `62025`, `62026`, … |
| MuMu Player | `7555`, newer builds `16384` |
| MEmu | varies per install; read it from the emulator's own ADB settings |
| Waydroid | `5555` |

Ports move between emulator versions. If the documented default fails, read the
port from the emulator's own settings rather than trying a list of guesses.

```powershell
.\scripts\device-connect.ps1 -Emulator -Port <port>
```

## Connection states

| State | Meaning | Action |
|---|---|---|
| `device` | Working | proceed |
| `unauthorized` | RSA prompt pending on the TV | accept it, tick "always allow" |
| `offline` | stale server handle | `adb kill-server`, reconnect |
| not listed | unreachable or ADB off | check toggle, subnet, AP isolation |

## Reaching a device on another subnet

Do not attempt broad scans. Ask the user to either:

- move both machines to the same network, or
- set up a port forward on the router for TCP `5555` to the device, or
- use a VPN that bridges the two networks

## Security note

Network ADB gives full shell access to the device to anyone on the LAN who is
authorised. Advise the user to turn ADB debugging back **off** once provisioning is
complete on a shared network.
