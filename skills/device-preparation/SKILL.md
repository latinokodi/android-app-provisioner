---
name: device-preparation
description: Enable developer mode and ADB debugging on Fire TV, Firestick, Android TV, Google TV, Android TV boxes, and Android-based smart TVs, then connect to them over the network from a computer. Use when a user needs to prepare a TV device for sideloading, when ADB cannot see their TV, when the connection is refused or unauthorized, or when they ask how to enable debugging on a specific streaming device.
---

# Device Preparation

Most users are on a **living-room device**, not a phone tethered by USB. Treat
network ADB as the default and USB as the exception.

**Do not assume an emulator.** Only follow emulator instructions if the user says
so explicitly. Emulator-specific behaviour (`127.0.0.1:<port>`, x86_64-only ABIs)
does not apply to real hardware and will send you down the wrong path.

## Step 0 — Identify the device family

Ask, do not infer:

> "Which device are you setting up?"
>
> - **A. Amazon Fire TV / Firestick / Fire TV Cube / Fire TV Edition**
> - **B. Android TV or Google TV device** — Chromecast with Google TV, Nvidia
>   Shield, Mi Box, Sony, TCL, Hisense, Philips
> - **C. A generic Android TV box** — Amlogic/Rockchip boxes, often unbranded
> - **D. An Android phone or tablet**
> - **E. An emulator running on this computer** — only if you actually have one

The answer determines the exact menu path, which differs on every family.

---

## A. Amazon Fire TV / Firestick

Amazon hides developer options behind a seven-tap ritual, and the path changed
between FireOS versions.

### Enable developer options

1. **Settings → My Fire TV → About**
2. Highlight the device name (e.g. "Fire TV Stick") and **click it 7 times**
3. A toast appears: *"You are now a developer"*

### Enable ADB debugging

1. **Settings → My Fire TV → Developer Options**
2. Turn **ADB Debugging** to **ON**
3. Turn **Apps from Unknown Sources** to **ON**
4. Confirm the warning

> On FireOS 7 and later, "Apps from Unknown Sources" may be per-app rather than
> global. If so, you grant it to the specific installer app you use.

### Find the IP address

**Settings → My Fire TV → About → Network**

Write down the address (e.g. `192.168.1.42`). ADB uses port `5555`.

### Connect

```powershell
.\scripts\device-connect.ps1 -HostAddress 192.168.1.42
```

First connection shows a prompt on the TV:

> **"Allow USB debugging?"** with the computer's RSA fingerprint.

Tick **"Always allow from this computer"** and press **Allow**. Missing this step
is the single most common reason a Fire TV shows as `unauthorized` forever.

### Fire TV caveats

| Issue | Cause | Fix |
|---|---|---|
| ADB turns itself off | FireOS disables it after major updates | re-enable in Developer Options |
| `connection refused` | ADB debugging is off, or device asleep | wake the device, re-enable |
| `unauthorized` persists | prompt was dismissed without enabling "always allow" | revoke authorisations, reconnect |
| Cannot reach device | different subnet, guest Wi-Fi, or AP isolation | same network, client isolation off |

---

## B. Android TV / Google TV

### Chromecast with Google TV

1. **Settings → System → About**
2. Click **Android TV OS build** 7 times
3. **Settings → System → Developer options → USB debugging** → ON
4. Note the IP: **Settings → Network & Internet → (your network) → IP address**

### Nvidia Shield

1. **Settings → Device Preferences → About**
2. Click **Build** 7 times
3. **Settings → Device Preferences → Developer options → USB debugging** → ON

### Sony / TCL / Hisense / Philips Android TVs

1. **Settings → About** (or System → About)
2. Click **Build** 7 times
3. **Settings → System → Developer options → USB debugging** → ON
4. Some sets also need **Network debugging** enabled

### Android 11+ wireless debugging

Newer Google TV builds may expose **Wireless debugging** instead of USB debugging.
That uses a pairing code and a dynamic port:

1. **Developer options → Wireless debugging** → ON
2. Tap **Pair device with pairing code**
3. Read the on-screen `IP:port` and the 6-digit code

```powershell
.\scripts\device-connect.ps1 -Pair -HostAddress 192.168.1.50 -PairPort 41234
# prompts for the 6-digit code
```

After pairing, connect to the separate *connect* port shown on the same screen —
not the pairing port. They differ.

---

## C. Generic Android TV boxes

Menu paths vary wildly. Look for any of:

- **Settings → About → Build** (7 taps)
- **Settings → Advanced → Developer options**
- **Settings → System → Developer options**
- A vendor app such as "Developer Tools" or "ADB Switch"

Many boxes also expose a **Network ADB** toggle directly in settings — if you see
it, that is all you need.

Port is usually `5555`. Some vendor boxes use `5556` or `5037`.

---

## D. Android phone or tablet

Two options, and the user should choose:

**Wireless (no cable) — Android 11+:**

1. **Settings → About phone → Build number** (7 taps)
2. **Developer options → Wireless debugging** → ON
3. Pair with code, then connect

**USB:**

1. **Developer options → USB debugging** → ON
2. Connect the cable, accept the RSA prompt on the phone

```powershell
.\scripts\adb.ps1 -Action detect
```

---

## E. Emulator (only when explicitly requested)

Emulators expose ADB on a loopback port. **Do not apply any of this unless the user
says they are on an emulator.** Ports per vendor are in
[`device-connections.md`](../../reference/device-connections.md).

```powershell
.\scripts\device-connect.ps1 -Emulator -Port <vendor-port>
```

---

## Step 1 — Discover without knowing the address

If the user does not know the IP, try mDNS first. Modern ADB advertises devices on
the local network:

```powershell
.\scripts\device-connect.ps1 -Discover
```

This runs `adb mdns services` and lists anything advertising `_adb-tls-connect`.
If that returns nothing (common on FireOS, which does not advertise), you must get
the address from the device's own network settings screen.

## Step 2 — Verify you are talking to the right box

```powershell
.\scripts\adb.ps1 -Action prop -Prop ro.product.model
.\scripts\adb.ps1 -Action prop -Prop ro.product.cpu.abilist
.\scripts\adb.ps1 -Action prop -Prop ro.build.version.release
```

Ask the user to confirm the model string matches their device. It is the cheapest
way to catch a connection to the wrong TV in a house with several.

## Step 3 — Persistence

Network ADB does not survive a reboot. Either reconnect each session, or note the
address so reconnecting is one command.

Some Fire TV firmware silently disables ADB debugging after an update. If a
previously working connection starts refusing, check that toggle first.

## Guardrails

- Never scan the user's network aggressively; ask for the IP instead
- Never assume emulator defaults on real hardware
- Never enable "apps from unknown sources" without telling the user what it means
- Always confirm the model string before installing anything
