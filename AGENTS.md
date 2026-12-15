# iPad Display Switch

Personal macOS menu-bar utility for Eitan's always-on desk iPad: switch between
Universal Control (Mac keyboard/mouse drive iPadOS) and Sidecar (iPad as an
extended display), launch at login, and restore the chosen mode after wake.

## Stack and constraints

- Swift 6, SwiftPM, AppKit menu-bar app (`LSUIElement`), macOS 27, Apple Silicon.
- Built for Eitan's own Mac only: signed with the local "Apple Development"
  identity, no App Store, no notarisation, no sandbox.
- Sidecar has no public API. All private API use lives in
  `Sources/IPadSwitchCore/SidecarCoreBackend.swift`, resolved at runtime
  (`NSClassFromString`, `responds(to:)`). A miss must surface a clear message and
  the fallback (open Displays settings), never a crash or silent no-op.
- Ask Eitan before installing anything, adding login items, changing system
  settings or requesting Accessibility/Automation permissions.

## Layout

- `Sources/IPadSwitchCore` - mode model, reconciler with retry/backoff, backend
  protocol and the SidecarCore backend. Testable without an iPad.
- `Sources/IPadDisplaySwitch` - menu-bar UI, wake observers, login item.
- `Tests/IPadSwitchCoreTests` - unit tests with a fake backend.
- `scripts/build-app.sh` - builds, bundles, signs and installs to `~/Applications`.
- `docs/manual-checklist.md` - manual checks that need the real iPad.

## Commands

- Test: `swift test`
- Build and install app: `scripts/build-app.sh`

## Verified facts (macOS 27.3, 2026-12-15, Eitan's iPad Pro)

- `SidecarDisplayManager` connect/disconnect work without entitlements (~1.5 s).
- After Sidecar disconnects, Universal Control resumes immediately: UC mode =
  "Sidecar disconnected". The app does not touch UC settings (Eitan allowed
  toggling UC `enabled` if ever needed; it was not).
- macOS drops Sidecar ~8 s after wake; reconnecting afterwards works.
- UC arrangement lives in an opaque hashed plist
  (`defaults -currentHost read com.apple.universalcontrol Configuration`) with no
  callable API: the app only opens Displays settings for it.

- macOS saves display modes per set of connected displays. Mirroring drops the
  main display to a shared resolution; un-mirroring must restore the remembered
  main mode or the "main + iPad" set keeps the low resolution (bug found and fixed
  2026-12-15).
- Keyboard-layout APIs (TIS/UCKeyTranslate) abort off the main thread.

## Decisions

- Reconcile only on events (menu click, hotkey, wake, screens wake, unlock,
  display changes inside the 90 s wake window), never in a tight loop.
- Outside the wake window a drop with the iPad nearby = manual disconnect: the
  app adopts Universal Control instead of fighting it (`DropPolicy.swift`).
- Retries are capped (2/4/8/15 s, 20 s timeout per call); final failure shows an
  alert with "Open Displays Settings" for user actions, a warning icon otherwise.
- Extras chosen by Eitan: global hotkey ⌃⌥⌘I, state icon, force extend, iPad
  position (left/right/below) for Sidecar, app icon, and "open apps on iPad"
  (Accessibility API, opt-in; Eitan granted the permission on 2026-12-15).
