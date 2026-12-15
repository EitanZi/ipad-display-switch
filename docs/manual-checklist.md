# Manual checklist

Automated: `swift test` covers retries/backoff, device selection, idempotency,
the drop policy and placement math. Everything below needs the real iPad.

Prerequisites: iPad awake, unlocked, near the Mac; app running from
`~/Applications/iPad Display Switch.app`.

| # | Feature | Steps | Expected |
|---|---------|-------|----------|
| 1 | Switch to Sidecar | Menu → Extended Display (Sidecar) | Within ~2 s the iPad shows the Mac desktop; icon = two rectangles |
| 2 | Switch to Universal Control | Menu → Control iPad (Universal Control) | Sidecar ends; moving the pointer past the edge controls iPadOS |
| 3 | Hotkey | Press ⌃⌥⌘I twice | Toggles Sidecar on, then off |
| 4 | Position | In Sidecar, iPad Position → Left, Right, Below | The iPad display moves; pointer crosses on that side |
| 5 | Force extend | Displays settings → set the iPad to Mirror; wait | App switches it back to extended within a second or two |
| 6 | Keep after wake | Sidecar mode, Keep Mode After Wake on; Apple menu → Sleep; wait 1 min; wake and unlock | Sidecar is back within ~30 s without clicks |
| 7 | Keep off | Turn Keep Mode After Wake off; repeat 6 | iPad stays in Universal Control; app mode shows Universal Control |
| 8 | Manual disconnect respected | Sidecar mode; disconnect via Control Center → Screen Mirroring | App does not reconnect; mode shows Universal Control |
| 9 | Launch at login | Tick Launch at Login; log out and back in | App icon appears in the menu bar; mode restored |
| 10 | Failure path | Lock the iPad screen and turn Wi-Fi/Bluetooth off on the iPad; choose Sidecar | Alert with the reason and "Open Displays Settings"; icon = warning |
| 11 | Displays fallback | Menu → Open Displays Settings… | System Settings opens on the Displays pane |
| 12 | iPad comes back (not verified) | Sidecar mode; take the iPad away until Sidecar drops; bring it back | Reconnects within ~30 s |
| 13 | Open apps on iPad | Tick the menu item, grant Accessibility; quit TextEdit; pointer on the iPad; launch TextEdit via ⌘Space | TextEdit window opens on the iPad |
| 14 | Change hotkey | Menu → Change Hotkey…; press a new combo (try it with the Russian layout) | Menu shows the Latin label; new combo toggles; old one no longer does |
| 15 | Resolution after mirror | Sidecar on; Displays → iPad → Mirror for main | App reverts to extended; main display keeps its usual resolution |

## Last run: 2026-12-15, macOS 27.3 (26C5056a), iPad Pro, Wi-Fi

| # | Result |
|---|--------|
| 1, 2, 3, 4, 11 | Pass (Eitan) |
| 5 | Pass: mirror set in Displays reverted to extended |
| 6 | Pass: wake 03:46:36, system dropped Sidecar at +7 s, app reconnected at +10 s; same drop seen in an earlier run without the app (+8 s) |
| 6 (display sleep only) | Pass: Sidecar survived `pmset displaysleepnow`; app reconcile was a no-op |
| 8 | Pass: log `inWindow=false nearby=true -> adoptUniversalControl` |
| 9 | Partial: login item registered and allowed (`sfltool dumpbtm`); logout/login not yet done |
| 13 | Pass (Eitan) |
| 7, 10, 12 | Not run |

| 14, 15 | Pass (Eitan, after fixing the resolution bug found in run 5) |
