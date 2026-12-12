# PixelMe components

Source of truth for values: `tokens.json` → `gen_tokens.py` → `DesignTokens` (Swift), `tokens.css` (site).
Screens and flows: `replica/recon.md` (S01–S17, F01–F11). Architecture: `replica/architecture.md`.

PixelMe has two kinds of UI, and they're designed differently:

1. **The overlay** (S02–S08). Custom-drawn with Core Graphics over *any* app's pixels. This is the product, so this is where the design system lives. Every part must stay readable on white, black, photos and busy UI, which is why every line has a halo and every label picks its own appearance.
2. **Windows** (S01, S09–S16). Menu, Preferences, onboarding, tutorial, licence. Use **native AppKit / SwiftUI controls** with system semantic colours (`labelColor`, `controlAccentColor`, ...). They get Dark Mode, Increase Contrast, VoiceOver and keyboard navigation from macOS for free; restyling them would make PixelMe feel less like a Mac app. Tokens apply only to the custom pieces (onboarding illustrations, tutorial canvas, licence status badge).

## What we take, what we don't

- **Taken: the system.** A dark pill label next to the cursor, a hairline measuring line with end caps, a tinted box for an area, thin guides with distance badges, screen-wide crosshair lines. These are the established patterns of the whole category (xScope, Shottr, PixelSnap, browser dev tools) and users expect them.
- **Not taken:** PixelSnap's coral/red measuring colour, blue guides, app icon, menu bar glyph, sounds and copy. Our placeholders are violet measuring and teal guides; `/replica-brand` replaces them. Icons come from SF Symbols (Apple-licensed for Mac apps) or Lucide (ISC) for the site. Sounds use `NSSound` system sounds or our own recordings.
- **Font:** the macOS system font (SF Pro) via `NSFont.systemFont`, which is how every Mac app gets it. Numbers in labels use `monospacedDigitSystemFont` so values don't jitter as they change. The website uses Inter (OFL).

### Measured from the original (public marketing images, reduced scale, so approximate)

| role | original | PixelMe placeholder |
| --- | --- | --- |
| measure line / area stroke | coral, about `#E8705F` (brand colour) | `overlay-measure` `#7C3AED` |
| area fill | the same coral at about 20–25% | measure at 16% |
| guide | blue, about `#4F7BEA`, 1 px | `overlay-guide` `#0B7FA3` |
| label | near-black pill about `#323232`, white text, small semibold, about 4 px radius, "79x116 px" | `overlay-label-bg` `#1C1D21` at 92%, `label` type 11/14/600, radius 4 |
| guide badge | the same dark pill, "200px" | the same as the label |
| greys | 4 visible on the site; the app itself is mostly system chrome | 5 light + 5 dark UI greys |

## Overlay components

Draw order, bottom to top: area fills → guides → measuring lines and area strokes → handles → labels and badges → toast and chips. Labels always win; nothing is drawn over a value.

Units are points; drawing snaps to the backing pixel grid (0.5 pt offsets on 1x, whole points on 2x) so hairlines stay crisp. Every overlay part is drawn into a layer by a pure function `draw(in: CGContext, ...)` in `PixelMeUI`, which is what the gallery renders.

### Measurement label (pill)

```
Measurement label
  variants  dark (default), light (auto-contrast over dark content)
  content   value only "128", pair "128 × 64", with units "128 × 64 pt" (units muted), with ratio "16:9" (muted)
  size      height 18, padding-x 6, radius 4, type label 11/14/600, monospaced digits
  states    live (follows cursor), held (stays put), selected (1 pt measure-colour ring), copied (flashes toast)
  placement 12 pt below-right of the cursor or item; flips side within 4 pt of a screen edge; never under the notch
  tokens    overlay-label-bg at 92% + shadow label, text overlay-label-text, muted overlay-label-text-muted
            (light variant: label-bg-light, label-text-light, label-text-muted-light)
  auto      AutoContrast.appearance(forBackgroundLuminance:) chooses the variant with the higher contrast
            against the average luminance under the label (crossover at about 0.2)
  a11y      the overlay panel is an accessibility element whose value is the current measurement
            ("Width 128 points, height 64 points"); VoiceOver announces each change, throttled to 2 a second
  used on   S02, S03, S04, S08
```

### Measuring line

```
Measuring line
  variants  horizontal, vertical; with caps (default) or open-ended at the screen edge
  size      line 1, halo 1 each side, caps 6 long and perpendicular
  states    live, held (H/V), snapped to a guide or area (cap turns into a 3 pt dot)
  tokens    overlay-measure on an overlay-halo halo (5.7:1, so it's visible on any background)
  a11y      the label carries the value; the line is decoration
  used on   S02, S08
```

### Size indicators

```
Size indicators (preference, off by default)
  what      small ticks with caps 10 pt outside the top and left edges of an area, so W and H read separately
  tokens    as Measuring line
  used on   S02, S03
```

### Area box

```
Area box
  variants  snapped (solid stroke), raw / no snap (dashed 4-3 stroke)
  size      stroke 1 (selected 1.5), fill measure at 16%
  states    dragging (live box, no handles), snapped, selected (handles + label), moving (Space or ⇧),
            resizing (⇧ = ratio lock, shows ratio), nothing found (stays as drawn, raw style), held in background
  tokens    overlay-measure stroke on halo, fill overlay-measure at area-fill-opacity
  a11y      each area is an accessibility element (role "group", label "Area 2: 128 by 64 points");
            Tab cycles areas, ⌫ deletes, arrows nudge
  used on   S03, S06, S07, S08
```

### Resize handles

```
Resize handles
  variants  8 handles (4 corners, 4 edges); edge handles hidden when that side is under 24 pt
  size      7 × 7, radius 1.5
  states    default, hover (cursor changes to resize), dragging
  tokens    fill overlay-handle-fill, stroke overlay-measure 1
  used on   S03
```

### Guide line

```
Guide line
  variants  horizontal, vertical, midpoint (dashed 4-3)
  size      line 1 + halo, hit area 6
  states    placing (follows cursor, label shows its position), placed, snapped (3 pt dot at the snap point),
            hover (line 1.5), selected (1.5 + label), being nudged by arrows
  tokens    overlay-guide on overlay-halo (4.6:1)
  a11y      "Vertical guide at 320 points"; Tab cycles guides; ⌫ deletes
  used on   S04, S08
```

### Distance badge

```
Distance badge
  what      a measurement label between two parallel guides, or between a guide and the screen edge,
            centred on a thin connector line in the guide colour
  tokens    as Measurement label, connector overlay-guide
  used on   S04
```

### Crosshair

```
Crosshair
  what      screen-wide horizontal and vertical lines through the cursor, while ⇧ is held
  tokens    overlay-crosshair on halo, line 1
  states    on, off (no animation)
  used on   S05
```

### Overlay cursor

```
Cursor
  variants  crosshair (measure), open hand / closed hand (move), resize arrows, guide placement (axis glyph)
  states    shown, hidden (preference)
  notes     built from system cursors where they exist (NSCursor.crosshair, resize cursors); a custom
            crosshair has a 1 pt dark outline so it reads on white
  used on   S02–S06
```

### Toast

```
Toast
  what      short confirmation near the cursor: "Copied 128 × 64", "Saved to Desktop", "Tolerance: high"
  size      height 28, padding-x 10, radius pill, type headline 13/600
  states    appear (fade + 4 pt rise, fast 100 ms), hold 1.2 s, fade out; Reduced Motion = no movement, just show/hide
  tokens    overlay-toast-bg at 92%, overlay-toast-text, shadow pop; auto contrast like the label
            (light variant over dark content), and so does the "Frozen" chip
  a11y      posted as an accessibility announcement (NSAccessibility.post .announcementRequested)
  used on   S02, S03, S06
```

### Overlay window

```
Overlay window
  variants  interactive (key, takes mouse), background (click-through, held items only), frozen (stream paused)
  states    appearing (no fade: measuring must feel instant), active, background, frozen (small "Frozen" chip top-centre)
  notes     one NSPanel per display; see architecture "Parts that bite" for level, Spaces and focus rules
  a11y      a frozen or background state is announced; Esc always closes, whatever the state
  used on   S02–S08
```

### Screenshot capture region

```
Screenshot region
  what      while hovering the screenshot action, shows the exact capture rect including padding
            as a dashed outline outside the area box
  tokens    overlay-measure dashed 4-3, no fill
  used on   S06
```

## Window components (native)

| component | built with | variants / states | notes | used on |
| --- | --- | --- | --- | --- |
| Menu bar menu | `NSStatusItem` + `NSMenu` | icon shown / hidden; tolerance submenu with a checkmark on the current level | template-image SF Symbol so it tints with the menu bar | S01 |
| Context menu | `NSMenu` on right-click / ⌃-click | per item: Copy size, Copy CSS, Screenshot, Guides from edges, Delete | keyboard: ⌘C etc. shown as key equivalents | S07 |
| Preferences window | SwiftUI `Settings` + `TabView` toolbar style | General, Appearance, Shortcuts, Screenshots, Integrations, Licence | standard 13 pt Form, grouped style | S09–S14 |
| Toggle | SwiftUI `Toggle` (checkbox style on macOS) | on, off, disabled + explanation | label is a full sentence | S09–S13 |
| Popup / segmented | `Picker` | theme (System/Light/Dark), unit, clipboard format | — | S10, S12 |
| Colour well | `ColorPicker` | measure colour, guide colour, "Reset" link | warns under it if a chosen colour drops below 3:1 against the halo | S10 |
| Slider + value | `Slider` + `TextField` | tolerance, padding | value in monospaced digits | S01, S12 |
| Shortcut recorder | `KeyboardShortcuts.Recorder` | empty, recording, set, conflict (inline warning) | one row per action in the architecture's action catalogue | S11 |
| App exclusion list | `Table` + `+ / −` buttons | empty ("Hotkey works in every app"), filled | `+` opens an app picker (NSOpenPanel on /Applications) | S11 |
| Folder picker | button + path control | default Desktop, custom, not writable (warning) | — | S12 |
| Integration row | icon + name + toggle + status | enabled, disabled, app not installed (dimmed, "Not installed"), needs Accessibility (button) | app icons come from the installed app via `NSWorkspace`, never bundled | S13 |
| Licence panel | SwiftUI form | trial (days left), active (email, "Deactivate this Mac"), grace, expired, invalid key, seat limit | status badge uses success / warning / danger tokens | S14 |
| Permission card | custom SwiftUI view | needed, granted (check), needs relaunch | big "Open System Settings" button, plain-language reason | S15 |
| Tutorial pager | custom SwiftUI view | step n of 5, back / next / skip | the practice canvas is our own drawn UI, never screenshots of real apps | S16 |
| Button | SwiftUI `Button` | default, prominent (`.borderedProminent`), destructive, link | system accent unless rebranded | all windows |

## Keyboard and screen reader rules (all components)

- Every overlay action has a key (architecture action catalogue); nothing is mouse-only.
- Esc is layered and always works: cancel drag → deselect → close overlay.
- Focus ring on windows: system default. In the overlay, the selected item gets a 1 pt `overlay-measure` ring outside the halo.
- Respect Reduce Motion, Increase Contrast (thicker lines: line 1.5, halo 1.5) and Reduce Transparency (labels fully opaque).
- Colour is never the only signal: raw areas are dashed, midpoint guides dashed, snapped points get a dot.

## Primitives built

`Sources/PixelMeUI/` holds the overlay primitives as pure Core Graphics drawing functions, and `PixelMeGallery` renders every component in every state onto light, dark and busy backgrounds:

```bash
swift run PixelMeGallery replica/design/gallery.png
```

That image is the design-system check: if a primitive is unreadable on any of the three backgrounds, fix the token, not the call site.
