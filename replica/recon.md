# Recon map: PixelSnap 2 (macOS desktop)

Scope: the whole app. Measuring, snapping, guides, crosshair, screenshots, preferences, onboarding, licensing, design-tool zoom integrations.
For: a rebranded product to sell (PixelMe) for designers and front-end developers on the Mac.
Date: 2026-12-12
Original version studied: 2.6.5 (changelog, Setapp listing). Minimum macOS 12.0.

## Ground rules followed

- Public sources only. No account, no download of the app, no binary inspection.
- The EULA (pixelsnap.com/eula, updated 2025-06-16) forbids licensees to "reverse engineer" or make derivative works of the application. So this map is built from the public site, the changelog and third-party reviews, **not** from running a licensed copy and taking it apart. If you own a licence, using the app normally to watch behaviour is fine; disassembling it, or lifting its icons, sounds, copy or code, is not.
- Screenshots in `replica/screens/` are of the public marketing site, kept for layout reference only. They are git-ignored and never ship.
- Anything below that is not stated in a source is marked **guess**.

## Sources

| # | source | URL | notes |
| --- | --- | --- | --- |
| 1 | marketing site | https://pixelsnap.com/ | feature list, the 2.0 "30+ changes" list, integrations, Touch Bar, appearance |
| 2 | changelog | https://pixelsnap.com/changelog | the best source: 1.0.1 → 2.6.5, almost every interaction key is named here |
| 3 | FAQ | https://pixelsnap.com/faq | licensing, seats, CleanShot not required, no Windows, no trial |
| 4 | pricing | https://pixelsnap.com/buy | one-time: $39 / 2 Macs $69 / 5 Macs $159 / 10 Macs $309; 20% off for CleanShot users, 30% students; also on Setapp |
| 5 | EULA | https://pixelsnap.com/eula | no reverse engineering or derivative works |
| 6 | Setapp listing | https://setapp.com/apps/pixelsnap | "Find Dimensions" menu item, tolerance in menu bar, export location, 99% of 1,508 ratings |
| 7 | Setapp reviews | https://setapp.com/apps/pixelsnap/customer-reviews | complaints: lock-ups on macOS 27, no real-world units, Setapp nag |
| 8 | review | https://thesweetbits.com/tools/pixelsnap-app/ | H / V to hold, right-click menu, clipboard "format of your choice", Screen Recording permission |
| 9 | review (pt-BR) | https://macmagazine.com.br/post/2021/01/20/todo-designer-precisa-ter-o-pixelsnap-instalado-no-mac/ | price, CleanShot link |
| 10 | Product Hunt | https://www.producthunt.com/products/pixelsnap | launch 2019-05-21, little product detail |
| 11 | alternatives | https://alternativeto.net/software/pixelsnap/ | competitors: Shottr, xScope, Screen Ruler, Meazure, ... |
| — | review | https://www.podfeet.com/blog/2020/11/pixelsnap/ | refused (HTTP 403), not used |
| — | walkthrough video | "Watch the video" on the home page | not watched; worth a manual pass to confirm the guessed keys |

Not available: no public help centre, no API, no App Store listing (sold direct and via Setapp).

## Core loop

Press a global hotkey, point or drag at anything on screen, and read its exact size in points (corrected for Retina and design-tool zoom) in under a second, then copy it or hold it on screen.

## Screens

PixelSnap is a menu-bar app; most "screens" are states of one full-screen transparent overlay.

| ID | screen | route / how to reach | purpose | key components | states seen |
| --- | --- | --- | --- | --- | --- |
| S01 | Menu bar icon & menu | click menu bar icon; right-click icon starts measuring (2.5.1) | entry point, tolerance, prefs, quit | menu, tolerance submenu, "Find Dimensions" | normal, hidden icon (pref), **guess:** clear all, restore session items |
| S02 | Overlay: Distance tool | global hotkey, menu "Find Dimensions", or click Dock icon (2.0) | live horizontal + vertical distance from cursor to nearest edges | crosshair cursor, red measuring lines, dimension label pill, W/H indicators | hovering, held H/V (lines frozen), snapped to guide/object (2.5), units shown/hidden, cursor shown/hidden, light/dark |
| S03 | Overlay: Area (object) tool | drag in overlay; **guess:** tool key | drag a rough box, it snaps to the object's bounds | selection rect, resize handles, size label, aspect-ratio label | dragging, snapped, unsnapped (right-drag or ⌘ held), moving (Space or ⇧-drag), resizing with ⇧ for ratio/square, multiple rects, empty (nothing found), low contrast (tolerance) |
| S04 | Overlay: Guide tool | **guess:** tool key or menu | add horizontal / vertical guides to check alignment | guide lines (blue), distance badges between guides and to screen edges, midpoint snap | adding (arrow keys fine-tune, 2.6.3), snapped to object/area/midpoint, distances under the notch (2.6), many guides |
| S05 | Overlay: Crosshair mode | hold ⇧ (1.3) | full-screen horizontal + vertical lines through the cursor | screen-wide lines | on, off |
| S06 | Overlay: Screenshot | in area tool press C (copy) or S (save) | export a measured area as an image | capture region, padding preview when hovering screenshot button (2.6.1) | with padding, padding toggled with ⌥, retina 2x / downscaled 1x, sound on/off, via CleanShot or built-in |
| S07 | Object context menu | right-click (or ⌃-click) an area/object (2.6) | per-object actions | context menu | **guess:** copy size, screenshot, remove, convert to guides |
| S08 | Background (held) measurements | switch away from the app (2.1) | measurements and guides stay on screen while you work in other apps | non-interactive overlay | visible, cleared ("Clear all", 2.3) |
| S09 | Preferences: General | menu → Preferences | launch at login, menu bar icon, background mode, restore session, language | checkboxes, popups | **guess** on exact grouping |
| S10 | Preferences: Appearance | Preferences tab | light/dark, colors, units, cursor, W/H indicators, aspect ratio, auto contrast | color wells, segmented control, toggles | light, dark |
| S11 | Preferences: Shortcuts | Preferences tab | global hotkey, every in-overlay key, apps where hotkey is disabled (2.3.4) | shortcut recorder, app list with +/- | recording, conflict (**guess**), F-keys allowed (2.3.2) |
| S12 | Preferences: Screenshots | Preferences tab | save location, padding, downscale retina, sound, clipboard format | folder picker, slider/stepper, toggles, format popup (text/CSS/SASS) | — |
| S13 | Preferences: Integrations | Preferences tab | Sketch, Figma, Affinity zoom correction; CleanShot | toggles, "not installed" state | enabled, disabled, app missing |
| S14 | Preferences: License | Preferences tab or first launch | enter key, see seat, deactivate | text field, button | unlicensed, active, invalid key, seat limit, Setapp build (no licence UI) |
| S15 | Onboarding: permissions | first launch | grant Screen Recording (and **guess:** Accessibility for integrations) | permission cards, "Open System Settings" button | not granted, granted, needs relaunch, Catalina+ edge cases (2.2.3, 2.6.1) |
| S16 | Onboarding: tutorial | after permissions (2.0) | teach hotkey, distance, area, guides on a practice canvas | step pager, sample UI to measure | light, dark (2.3) |
| S17 | Touch Bar strip | while overlay active on a Touch Bar Mac | switch tools, actions | Touch Bar buttons | — (hardware is gone; see out of scope) |

17 screens.

## Flows

```
F01 Measure the distance between two elements
    any app -> hotkey -> S02 hover -> read label -> (H or V to hold) -> copy -> Esc
    happy path: 1 hotkey + 0 clicks + 1 key to copy = 2 actions
    edge: low-contrast or shadowed edges (raise tolerance), mixed-DPI displays, cursor on display edge (1.4.1 crash),
          full-screen app, notch area, content moving under the cursor (freeze screen, 1.2)

F02 Get an object's width and height
    hotkey -> S03 drag a loose box around it -> box snaps -> read W x H -> copy
    happy path: 1 hotkey + 1 drag + 1 key = 3 actions
    edge: nothing to snap to (stays as drawn), tiny objects (2.0 fix), want raw box (right-drag or hold ⌘),
          nudge box (Space / ⇧-drag), resize keeping ratio (⇧), Esc cancels mid-drag

F03 Measure several objects at once
    F02 repeated -> several rects stay on screen with labels -> distances between them (2.5 distance snaps to objects)
    happy path: 1 hotkey + n drags
    edge: overlapping rects, remove one (context menu, guess), clear all

F04 Check alignment with guides
    hotkey -> S04 place horizontal/vertical guides -> they snap to edges / area objects / midpoint -> read gaps
    happy path: 1 hotkey + 1 key/click per guide
    edge: fine-tune with arrows, guide distance to screen edges, many guides, guides under the notch

F05 Check alignment quickly
    hotkey -> hold ⇧ -> S05 crosshair -> release
    happy path: 1 hotkey + 1 modifier

F06 Share a measurement as an image
    F02 -> C (clipboard) or S (save to folder) -> optional padding (⌥ toggles) -> S06
    happy path: F02 + 1 key
    edge: retina 2x vs 1x, CleanShot installed (open in its overlay, respect its sound), Mail.app paste (2.0 fix)

F07 Measure inside a design tool at any zoom
    Figma/Sketch/Affinity at 200% -> hotkey -> F01/F02 -> values divided by zoom -> real design px
    edge: integration off, tool not frontmost, Figma full-screen (2.4.1), Figma updates break it (fixed 4 times in the changelog)

F08 First run
    download -> open -> S15 grant Screen Recording -> relaunch -> S16 tutorial -> S14 licence -> first hotkey
    happy path: ~6 clicks plus System Settings
    edge: permission denied, app missing from the permission list (2.6.1), Setapp build skips licence

F09 Make it fit my workflow
    S11 change global hotkey and in-overlay keys; disable the hotkey in apps that need it; S10 colours and units
    edge: shortcut conflicts, F-keys

F10 Come back to yesterday's measurements
    reopen -> restore previous session (2.6) -> rects and guides back where they were
    edge: display layout changed since, clear all

F11 Move a licence to a new Mac / add seats
    activate key on new Mac -> old one auto-deactivated; seats via web licence manager
```

11 flows. The number to beat: F01 in 2 actions and F02 in 3.

## Components

| component | variants | states | used on |
| --- | --- | --- | --- |
| Overlay window | interactive, background (click-through) | active, inactive, frozen frame | S02–S08 |
| Measuring line | horizontal, vertical | live, held (H/V), snapped | S02, S03 |
| Dimension label pill | distance, W x H, W x H + ratio, with/without units | auto contrast on light/dark content, near screen edge, under notch | S02–S04 |
| W/H indicator ticks | width, height | on/off pref | S02, S03 |
| Selection rect | snapped, raw | dragging, selected, moving, resizing, ratio-locked, multiple | S03, S06 |
| Resize handles | 8 handles | hover, drag | S03 |
| Guide line | horizontal, vertical, midpoint | adding, placed, snapped, selected | S04 |
| Distance badge | between guides, guide-to-edge | — | S04 |
| Crosshair | screen-wide | on/off | S05 |
| Custom cursor | crosshair, move, resize | shown/hidden pref | S02–S06 |
| Context menu | object, menu bar | — | S01, S07 |
| Menu bar menu | — | icon shown/hidden | S01 |
| Preferences window | tabbed toolbar | per tab | S09–S14 |
| Shortcut recorder | global, in-overlay | empty, recording, set, conflict | S11 |
| App exclusion list | — | empty, filled | S11 |
| Color well | measure colour, guide colour | — | S10 |
| Slider / stepper | tolerance, padding | — | S01, S12 |
| Toggle / checkbox | — | on, off, disabled | S09–S13 |
| Permission card | Screen Recording, Accessibility | needed, granted | S15 |
| Tutorial pager | step 1..n | — | S16 |
| Licence field | — | empty, checking, valid, invalid, seat limit | S14 |
| Feedback toast / sound | copied, saved | **guess** on visual feedback | S02, S03, S06 |

## Inferred data model

All local. No accounts, no server except licensing.

```
Preferences   launchAtLogin, showMenuBarIcon, backgroundMode, restoreSession, language,
              theme (light|dark|auto), measureColor, guideColor, showUnits, showCursor,
              showSizeIndicators, showAspectRatio, autoContrast, tolerance (0..high)
              evidence: changelog 2.0, 2.1, 2.5, 2.6; site "Change appearance", "Tolerance mode"
              confidence: high for the fields, guess for names and storage (UserDefaults)

Shortcut      action (find_dimensions | hold_h | hold_v | copy | screenshot_copy | screenshot_save |
              crosshair | guide_h | guide_v | clear_all | ...), keyCode, modifiers, isGlobal
              evidence: "Customize all shortcuts" (2.0), F-keys (2.3.2)
              confidence: high that it exists, guess on action list

ExcludedApp   bundleId, name                       (hotkey disabled while frontmost)
              evidence: changelog 2.3.4    confidence: high

ScreenshotSettings  saveFolder, padding (pt), downscaleRetina, playSound, useCleanShot
              evidence: 2.0, 2.1, 2.2.1, 2.5.2, setapp listing    confidence: high

ClipboardFormat  plain | css | sass (| json is ours, not theirs)
              evidence: SASS added 1.3, review "format of your choice"    confidence: medium

Integration   app (sketch | figma | affinity | cleanshot), enabled
              evidence: site, changelog 1.4, 2.4, 2.6.4 (XD removed)    confidence: high

Session       displayLayoutHash, savedAt, areas[], guides[], distances[]
              evidence: "restore the previous measurement session" (2.6)
              confidence: medium; fields are a guess

Area          id, displayId, rect (points), snapped (bool)
Guide         id, displayId, axis (h|v), position (points)
HeldDistance  id, displayId, origin, axis, length
              evidence: multiple objects, hold distance, guides (2.0)    confidence: medium

License       key, email, seats, activatedDevices[], channel (direct | setapp)
              evidence: FAQ, licence manager    confidence: high that it exists, fields guess
```

Relationships: Session 1-n Area, Session 1-n Guide, Session 1-n HeldDistance; Preferences 1-n Shortcut, 1-n ExcludedApp, 1-n Integration; License 1-n Device.

## Feature matrix

See `features.csv`. Must: 21, should: 19, could: 10, skip: 5.

## Out of scope (cannot or should not be cloned)

- **The name, icon, marketing copy, sounds and site imagery.** PixelSnap, MTW and CleanShot are their marks. PixelMe needs its own brand (`/replica-brand`).
- **CleanShot as a bundled partner.** It is MTW's sister product. The clone can hand screenshots to any tool through public mechanisms, and could support CleanShot's public URL scheme, but the "20% off for CleanShot users" deal and the native coupling are theirs.
- **Setapp distribution and its review base** (99% of 1,508). A partner deal and their users; you'd have to apply on your own.
- **Adobe XD integration.** The original removed it in 2.6.4 and XD is in maintenance; skip.
- **Touch Bar.** Apple dropped it from every Mac; not worth building.
- **Their licence server (Paddle + License Manager).** Rebuild with your own provider (Paddle, Lemon Squeezy, or the App Store), not theirs.

## What the existing repo already has

`Sources/` holds a ~1,100-line skeleton (overlay, Sobel edge detector, snap engine, guides, clipboard export, zoom bridges, permissions) written from an earlier spec. It doesn't change this map. `/replica-diff` will score it against `features.csv`. One thing to check early: `RealtimeCaptureEngine` uses `CGDisplayCreateImage`, which is deprecated in favour of ScreenCaptureKit on current macOS.

## Opportunities seen in public feedback

- Lock-ups on macOS 27 (three Setapp reviews, Oct–Nov 2026): an overlay that grabs all input must never trap the user. A watchdog and a guaranteed Esc / hotkey exit are a selling point.
- No real-world units (Setapp review, 2025-06-17): offer optional physical units calibrated to the display's PPI.
- No trial (FAQ): a trial is an easy edge.
- Pricing anchor: $39 one-time, 1 Mac.

## Size

Screens 17, flows 11, entities 10 (all local). Hard parts:

1. **Fast, accurate snapping on live pixels.** Edge detection with a tolerance control that handles shadows, gradients and anti-aliasing, at 60 fps, on mixed-DPI multi-display setups, via ScreenCaptureKit.
2. **The overlay itself.** A borderless window above everything, including full-screen apps, every Space and the notch, that captures input without breaking focus and returns focus after a screenshot. It switches to click-through in background mode, and it must never lock the machine.
3. **Design-tool zoom correction.** Reading the current zoom from Figma, Sketch and Affinity reliably. Figma broke the original's integration at least four times.

Also: global hotkeys with per-app exclusion, permission onboarding across macOS versions, licensing and activation, 7-language localisation.

Size: **M** (a few weeks) for the must + should rows on one developer's time. Integrations, licensing, localisation and polish push it toward L. No promise of pixel-identical behaviour: several in-overlay keys are guesses until confirmed against the original's video or a legitimately owned copy.
