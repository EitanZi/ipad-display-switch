# iPad Display Switch

A tiny macOS menu-bar app that switches a desk iPad between two modes:

- **Control iPad (Universal Control)** - the Mac's keyboard and mouse drive iPadOS.
- **Extended Display (Sidecar)** - the iPad becomes a second Mac display.

Built as a personal tool and shared as is. Tested on one setup only: Apple
Silicon Mac, macOS 27.3, iPad Pro over Wi-Fi. Not sandboxed, not notarised, no
prebuilt binaries: you build it yourself.

> **Unofficial.** Sidecar has no public API, so the app uses Apple's private
> `SidecarCore` framework. A macOS update can break it at any time (the app then
> says so instead of crashing). Not affiliated with Apple.

## Requirements

- Apple Silicon Mac with macOS 15 or later (tested only on macOS 27.3).
- An iPad that supports Sidecar and Universal Control, signed in to the same
  Apple Account, with Wi-Fi and Bluetooth on.
- Xcode (or the Command Line Tools) with Swift 6.

## Features

- Mode switch in the menu bar, or a global hotkey (default **⌃⌥⌘I**, change it
  via **Change Hotkey…**; the label follows the Latin layout, the key works in any).
- **Keep Mode After Wake** (on by default): restores Sidecar after the Mac wakes,
  the screens wake or you unlock, and when the iPad comes back.
- **Launch at Login** (macOS login item via `SMAppService`).
- **iPad Position (Sidecar)**: left, right or below the main display, applied on
  every connect; also switches a mirrored iPad back to an extended display and
  restores the main display's resolution (mirroring lowers it, and macOS would
  otherwise remember the low resolution for the "main + iPad" set).
- **Open Apps on iPad When Pointer Is There** (off by default): when you launch
  an app while the pointer is on the iPad, its new windows are moved onto the iPad
  (centered, shrunk to fit). Needs the Accessibility permission, because it moves
  other apps' windows. Already running apps are not touched.
- Menu-bar icon shows the state: iPad (Universal Control), Mac + iPad
  (Sidecar; deliberately not the system's Screen Mirroring icon), arrows (switching), warning triangle (problem; hover for details).
- On failure: a clear message, **Try Again**, and **Open Displays Settings**.

## How it works

- **Universal Control mode = Sidecar disconnected.** Tested on macOS 27.3: when
  Sidecar disconnects, Universal Control takes over the iPad again immediately, so
  the app never touches Universal Control settings.
- **Sidecar** is driven through Apple's private `SidecarCore` framework
  (`Sources/IPadSwitchCore/SidecarCoreBackend.swift`, the only fragile file).
  Classes and selectors are looked up at runtime; if a macOS update breaks them, the
  app shows "not available on this macOS version" instead of crashing.
- **After wake**, macOS itself drops the Sidecar session about 8 seconds after
  the Mac wakes (measured), which is why you used to land in Universal Control.
  For 90 seconds after a wake the app reconnects on every drop, with retries at
  2/4/8/15 s and a 20 s timeout per attempt.
- **Manual disconnects are respected.** If you disconnect Sidecar yourself (e.g.
  Control Center) outside that window while the iPad is nearby, the app switches
  its mode to Universal Control instead of fighting you.
- **Universal Control arrangement** (where the iPad sits for the mouse) is stored
  by macOS in a private, opaque format. The menu opens Displays settings so you can
  drag it there; the app does not change it.

## Build and install

```sh
swift test               # unit tests (no iPad needed)
scripts/build-app.sh     # build, sign, install to ~/Applications and launch
```

Signing uses the local "Apple Development" identity (override with
`SIGN_IDENTITY=...`). A stable identity keeps the login item and the
Accessibility permission valid across rebuilds. Without a developer certificate,
sign ad hoc: `SIGN_IDENTITY=- scripts/build-app.sh` (macOS may then ask for the
Accessibility permission again after each rebuild).

Diagnostics without the menu:

```sh
.build/debug/IPadDisplaySwitch status    # devices and connected iPads
.build/debug/IPadDisplaySwitch sidecar   # connect
.build/debug/IPadDisplaySwitch uc        # disconnect Sidecar
```

What the app decided and why (wake, drops, reconnects):

```sh
/usr/bin/log show --last 1h --predicate 'subsystem == "com.eitanzi.ipad-display-switch"' --style compact
```

## After a macOS update

Run `IPadDisplaySwitch status`. If it lists no devices or the app reports
"not available", `SidecarCore` changed: check the class and selector names in
`SidecarCoreBackend.swift` (`SidecarDisplayManager`, `devices`,
`connectedDevices`, `connectToDevice:completion:`,
`disconnectFromDevice:completion:`). Then go through
`docs/manual-checklist.md`.

## License

[MIT](LICENSE)
