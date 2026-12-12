# Build log: PixelMe

One line per screen or milestone: ID, date, status, what is missing, what was harder than expected.
Screen IDs from `replica/recon.md`; order from `replica/architecture.md`.

| ID | date | status | missing | harder than expected |
| --- | --- | --- | --- | --- |
| M0 | 2026-12-12 | done | XcodeGen project (not installed here); a stable signing identity | The app target didn't compile (Swift 6 main-actor error) and the Accessibility check used an unwrapped CF key. `scripts/bundle-app.sh` stands in for the Xcode target: ad-hoc signed, so **every rebuild loses the Screen Recording grant** until an Apple Development certificate is used |
| S01 | 2026-12-12 | partial | tolerance submenu, Clear All, Restore Session, hide icon | — |
| S02 | 2026-12-12 | partial | confirmed working hands-on (1 display, opens in 225 ms); still missing: hold H/V; live frames (measures a still frame taken at activation); snapping to guides and areas | Mouse and key events: a non-activating panel + a local event monitor keeps the previous app frontmost and swallows typing. The window-server listing showed the first onboarding window opening *behind* other apps: `NSApp.activate(ignoringOtherApps:)` is a no-op for an accessory app on macOS 14+, so windows now use `orderFrontRegardless` at floating level |
| S15 | 2026-12-12 | partial | detect the grant without a relaunch; Accessibility card (only needed for integrations, M4) | Wrapping labels in AppKit stacks need `wrappingLabelWithString` and a width constraint. **First hands-on run failed:** the user granted Screen Recording and PixelMe kept asking. Two causes: (1) it trusted `CGPreflightScreenCaptureAccess`, now replaced by asking ScreenCaptureKit (`ScreenAccess.check`); (2) ad-hoc signing ties the grant to one binary's cdhash, so a grant given to an earlier build shows as "on" but ScreenCaptureKit answers -3801 (user declined). Fix for good: sign with an Apple Development certificate (`bundle-app.sh` now picks one up automatically). Diagnostics go to `~/Library/Logs/PixelMe/PixelMe.log` |
| S09–S14 | — | stub | the SwiftUI rebuild (M2) | — |

## Milestone 1 (vertical slice) status

Built: hotkey → ScreenCaptureKit capture of every display (own windows excluded) → one overlay panel per display → live distance under the cursor with auto-contrast label → ⌘C copy with toast → `[` / `]` tolerance → Esc closes. Watchdog armed while the overlay is up. VoiceOver announcements throttled to 2 a second.

Verified: `swift build` (0 warnings), `swift test` 68/68, bundle signs and launches, S15 renders (`replica/clone-screens/S15.png`).

Hands-on run 2026-12-12: the user confirmed hotkey, live distance, label and copy work on one display. The overlay opened in 225 ms (log), slower than "instant"; most of it is listing shareable content plus a full-resolution capture. M2 target: under 100 ms (cache the shareable content, capture only the cursor's display first). Not yet tried: two displays, full-screen apps, the watchdog stall path. `replica/clone-screens/S02.png` still to capture.

Getting the permission to stick took three tries on an ad-hoc signed build: macOS refused with -3801 and never listed the app, even after `tccutil reset`. Adding `build/PixelMe.app` by hand with **+** in System Settings worked. Until there is a signing certificate, repeat that after every rebuild.

## Deviations from architecture.md

- Swift language mode stays 5 (tools-version 5.9). Moving to Swift 6 mode is mechanical but touches every legacy file; do it with the M2 rewrite of `EdgeDetector` / `SnapEngine`.
- The old `DetectionTolerance` (Sobel code) and the new `Tolerance` (EdgeScanner) coexist until M2 replaces snapping.
- One still frame per activation instead of a live `SCStream`. Simpler and faster to open; content that changes while the overlay is up is measured as it was. The live stream lands with the freeze toggle in M3.
