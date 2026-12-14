# QX30 Scan

An iOS/iPadOS diagnostic app for the **Infiniti QX30** (Mercedes W176 / X156
platform), built to talk to a cheap **BLE ELM327 adapter** (Vgate iCar Pro BLE
and similar) and read *all* modules — not just the engine, the way generic apps
do.

This is **v0.1**: the plumbing works and the standard stuff (engine, codes, live
data, raw console) is usable. The deeper Mercedes modules are wired in but their
exact CAN addresses need confirming on the real car (see *Honest limits*).

---

## What it does today

- **Connect** to a BLE ELM327 adapter (auto-discovers the write/notify
  characteristics, so it works across most clone variants — no UUID guessing).
- **Initialize** for ISO 15765-4 CAN 11-bit / 500 kbps.
- **Scan modules** — probes a list of ECUs and shows which answer.
- **Read & clear fault codes** — OBD mode 03/04 for engine/transmission,
  UDS `19 02` / `14` for the Mercedes modules.
- **Live engine data** — RPM, coolant, intake temp, manifold pressure (boost),
  throttle, speed, with 1-second auto-refresh.
- **Raw console** — send any AT/OBD/UDS command and see the raw reply. This is
  your main tool for exploring modules.
- **Exchange log** — every byte in and out, timestamped and shareable. This is
  what you use to decode new modules (see below).

## Architecture

```
Sources/
  App/            app entry + Info.plist
  Models/         ECU, DTC, log + live-data types
  BLE/            BLEManager — CoreBluetooth, command queue, response framing
  Diagnostics/    ELM327 (init + addressing), DiagnosticService (scan/DTC/live),
                  MercedesECUs (address table), DTCDecoder
  ViewModels/     ScannerViewModel — ties it together, @Published UI state
  Views/          SwiftUI screens (Connect / Modules / Codes / Live / Console / Log)
```

Everything is async/await. One command is in flight at a time; responses are
accumulated until the ELM327 `>` prompt.

## Build & run

You need a Mac with Xcode. The project is generated with
[XcodeGen](https://github.com/yonsson/XcodeGen) so the repo stays clean.

```bash
brew install xcodegen      # once
cd QX30Scanner
xcodegen generate          # creates QX30Scanner.xcodeproj
open QX30Scanner.xcodeproj
```

In Xcode: select your iPhone, set your Apple ID under *Signing & Capabilities*
(a free Apple ID works for sideloading to your own phone), and run.

No Mac? Prefer not to use XcodeGen? Make a new iOS App project in Xcode and drag
the `Sources` folder in — the files are plain SwiftUI with no dependencies.

## How to use it on the car

1. Plug the adapter into the OBD port (left of the pedals, by the hood release).
2. Ignition on — engine running is best, so every module is powered.
3. **Connect** tab → Scan → tap your adapter → Initialize.
4. **Modules** → Scan all modules.
5. **Codes** → Read all, or read/clear a single module.

## Honest limits (read this)

- **Only the engine and transmission addresses are guaranteed.** They use the
  OBD-II standard IDs (`7E0/7E8`, `7E1/7E9`). The other modules (ABS, SRS,
  Parktronic, cluster, body, gateway) are **placeholder guesses** flagged
  *unverified* in the UI. Mercedes' real per-module CAN IDs for this car aren't
  public. Probing a wrong address is harmless — it just reports "not found".

- **No Xentry database.** Xentry's fault-code texts and live parameters are
  Mercedes' closed data; this app doesn't contain or depend on it. Standard
  OBD codes get a description; Mercedes-specific codes show as `code + status`
  until you add the text yourself in `MercedesDTCText`.

- **Read-only by design.** No coding, adaptations, or flashing. A cheap adapter
  plus a wrong write is how you brick a module.

## How to confirm a module's address (the legal way)

Decode your *own* car's traffic instead of copying a database:

1. Put a Y-splitter on the OBD port. A proper tool (e.g. a shop's Xentry) on one
   branch, this app's adapter on the other in listen mode.
2. Let the tool run a full scan. Watch the **Exchange log** here and note which
   request IDs get replies, and from which response IDs.
3. Add the confirmed module in **Modules → Add module address**, and record any
   code meanings you see on the tool's screen into `MercedesDTCText`.

A cheap ELM327 can lag on this firehose; an OBDLink CX/MX+ is steadier if the
iCar Pro drops frames.

## Roadmap

- Confirm real module addresses from captured traffic.
- Per-module live parameters (transmission, Parktronic) once decoded.
- Save/compare scan sessions.
- Freeze-frame data.

---

*Personal project for one specific car. Not affiliated with Infiniti, Nissan,
Mercedes-Benz, or Daimler.*
