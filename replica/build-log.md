# Build log: PixelMe

One line per screen or milestone: ID, date, status, what is missing, what was harder than expected.
Screen IDs from `replica/recon.md`; order from `replica/architecture.md`.

| ID | date | status | missing | harder than expected |
| --- | --- | --- | --- | --- |
| M0 | 2026-12-12 | done | XcodeGen project (not installed here); a stable signing identity | The app target didn't compile (Swift 6 main-actor error) and the Accessibility check used an unwrapped CF key. `scripts/bundle-app.sh` stands in for the Xcode target: ad-hoc signed, so **every rebuild loses the Screen Recording grant** until an Apple Development certificate is used |
| S01 | 2026-12-12 | partial | Restore Session, hide icon | Tolerance submenu, Clear All and Keyboard Shortcuts… added in M2 |
| S02 | 2026-12-12 | partial | confirmed working hands-on (1 display, opens in 225 ms); still missing: hold H/V; live frames (measures a still frame taken at activation); snapping to guides and areas | Mouse and key events: a non-activating panel + a local event monitor keeps the previous app frontmost and swallows typing. The window-server listing showed the first onboarding window opening *behind* other apps: `NSApp.activate(ignoringOtherApps:)` is a no-op for an accessory app on macOS 14+, so windows now use `orderFrontRegardless` at floating level |
| S15 | 2026-12-12 | partial | detect the grant without a relaunch; Accessibility card (only needed for integrations, M4) | Wrapping labels in AppKit stacks need `wrappingLabelWithString` and a width constraint. **First hands-on run failed:** the user granted Screen Recording and PixelMe kept asking. Two causes: (1) it trusted `CGPreflightScreenCaptureAccess`, now replaced by asking ScreenCaptureKit (`ScreenAccess.check`); (2) ad-hoc signing ties the grant to one binary's cdhash, so a grant given to an earlier build shows as "on" but ScreenCaptureKit answers -3801 (user declined). Fix for good: sign with an Apple Development certificate (`bundle-app.sh` now picks one up automatically). Diagnostics go to `~/Library/Logs/PixelMe/PixelMe.log` |
| S09, S11 | 2026-12-12 | partial | per-key rebinding of in-overlay keys, disabled-apps list | SwiftUI in an AppKit window; KeyboardShortcuts.Recorder for the start hotkey. Layout keys shown as typed on the user's keyboard via UCKeyTranslate |
| S10, S12, S13 | — | not started | Appearance, Screenshots, Integrations tabs (M3) | — |
| S14 | 2026-12-12 | skip | — | Built, then removed on the user's decision: PixelMe is free for now. Licence rules stay in Core, unused |

## Milestone 1 (vertical slice) status

Built: hotkey → ScreenCaptureKit capture of every display (own windows excluded) → one overlay panel per display → live distance under the cursor with auto-contrast label → ⌘C copy with toast → `[` / `]` tolerance → Esc closes. Watchdog armed while the overlay is up. VoiceOver announcements throttled to 2 a second.

Verified: `swift build` (0 warnings), `swift test` 68/68, bundle signs and launches, S15 renders (`replica/clone-screens/S15.png`).

Hands-on run 2026-12-12: the user confirmed hotkey, live distance, label and copy work on one display. The overlay opened in 225 ms (log), slower than "instant"; most of it is listing shareable content plus a full-resolution capture. M2 target: under 100 ms (cache the shareable content, capture only the cursor's display first). Not yet tried: two displays, full-screen apps, the watchdog stall path. `replica/clone-screens/S02.png` still to capture.

Getting the permission to stick took three tries on an ad-hoc signed build: macOS refused with -3801 and never listed the app, even after `tccutil reset`. Adding `build/PixelMe.app` by hand with **+** in System Settings worked. Until there is a signing certificate, repeat that after every rebuild.

## Milestone 2 status

Built: area tool with snapping (raw with right-drag or ⌘), click to select, ⌫, ⌘⌫ / menu Clear All, H / V held lines, G guide tool with Tab, guide gaps, layered Esc, settings window, tolerance submenu. The user confirmed all of it hands-on (build 12).

Then, from the user's notes on that run:
- **Soft shadows.** Areas didn't snap to cards with wide soft shadows: the shadow differed from the page by more than the tolerance, and the background guess sat inside it. Snapping now counts only the object side of sharp edges. Reproduced with a synthetic card in `ObjectSnapperTests`.
- **Tolerance keys** are physical positions: ´ and + on a Spanish keyboard. The Keyboard Shortcuts window shows them as typed.
- **No trial, no licence** (user decision).
- **Added:** loupe while placing or moving a guide and with the crosshair; movable guides with arrow pointers; magnetic ⇧ crosshair; C / S screenshots with measurements drawn on; arrow-key nudges. The user confirmed all of it hands-on (build 17). Guide moving stays as built: with the guide tool on, only guides of the placing direction can be grabbed (user decision); the Shortcuts window says so.

Opening time: 225 ms → about 150 ms (cached shareable content now 0 ms; capture ~60 ms; grey conversion ~85 ms in a debug build). Next: convert with vImage or capture straight to a luma plane, and ship release builds.

Tests: 107, all passing. Mistake on the way: one commit (f069e13) went in with 2 failing tests because the command chain didn't stop; the next commit fixed the bug they caught (a click near a crossing guide grabbed it instead of placing a new one), and commits are now gated on a green run.

## Deviations from architecture.md

- Licence record in a file, then removed with licensing. The Keychain store returns with a real signing certificate if licensing comes back.

- Swift language mode stays 5 (tools-version 5.9). Moving to Swift 6 mode is mechanical but touches every legacy file; do it with the M2 rewrite of `EdgeDetector` / `SnapEngine`.
- The old `DetectionTolerance` (Sobel code) and the new `Tolerance` (EdgeScanner) coexist until M2 replaces snapping.
- One still frame per activation instead of a live `SCStream`. Simpler and faster to open; content that changes while the overlay is up is measured as it was. The live stream lands with the freeze toggle in M3.

## After M3: hands-on fixes (2026-12-12)

| item | status | notes |
| --- | --- | --- |
| Guide tool: guide under the landing spot | done | Between 4 and 5 pt from a guide on an edge the preview snapped onto it while the grab missed it, so a click stacked an invisible copy and the drag moved nothing. Hover now covers that guide and the press grabs it. |
| Tolerance "ignore patterns" (5th level) | done | Brightness can't separate doodle wallpapers from real boundaries (WhatsApp: border +13, doodles −14, green bubble the same grey as the beige). The new level compares colour and only stops where the new colour fills a 6 × 7 px block, so strokes, text and hairlines are skipped. Colour is converted lazily, once per capture. Area snapping still uses brightness at this level (treated as high). |
| Units: points, pixels, screen pixels | done | Settings → Appearance. "Pixels" keeps point numbers with a px label (what Figma, Sketch and CSS call px); "Screen pixels" multiplies by the display's capture scale. Labels, guide gaps, loupe coordinates, ⌘C, its toast and VoiceOver all follow it. |
