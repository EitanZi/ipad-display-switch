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

## Decisions

- Reconcile only on events (menu click, system wake, screens wake, iPad
  reappearing), never in a tight loop, so a manual disconnect from Control
  Center is not fought.
- Retries are capped; on final failure show a notification-style alert with the
  fallback.
