# PixelMe

**Measure anything on your Mac's screen, to the pixel.** PixelMe lives in the menu bar: press a shortcut over any app and see distances, sizes and alignment instantly, with lines that snap to real edges.

![PixelMe measuring the free space inside a card and the gap between two cards](docs/images/measure.png)

## What it does

| | |
| --- | --- |
| ![An area snapped to a chart card, with handles and its size and ratio](docs/images/areas.png) | ![Guides on a window, the distance between them, and the loupe placing a guide on a button edge](docs/images/guides.png) |
| **Areas that snap to objects.** Drag a rough box around something and it shrinks to the object's edges, soft shadows included. Move it, resize it from its handles (⇧ keeps proportions), copy its size. | **Guides.** Press G and click to place vertical or horizontal guides. They snap to the nearest edge, show the distance between them, and move by dragging. A loupe shows exactly where they land. |
| ![The crosshair snapped to a chart bar's edge, with the loupe and the key tips card](docs/images/crosshair.png) | **Crosshair.** Hold ⇧ for lines across the whole screen that snap to nearby edges, with a loupe. Check at a glance what lines up with what. <br><br> **Key tips.** A small card in a corner shows the common keys for the tool you're using; ? hides it. |

And also:

- **Live distances** from the pointer to the nearest edges in every direction, stopping at your guides and areas too. Press H or V to keep a line on screen.
- **Edge tolerance** in five levels, from "any change is an edge" to **Ignore patterns**, which compares colour and looks past textured wallpapers, doodles, text and thin lines to find where a different area starts.
- **Screenshots** of the selected area with its measurements: C copies, S saves (folder, margin and Retina-to-1x options in Settings).
- **Stays with you:** measurements can remain on screen after closing (click-through) and come back the next time PixelMe opens.
- **Fits your Mac:** labels switch between dark and light for contrast, colours are configurable, keys are shown as they appear on your keyboard layout, and you can list apps that keep the start shortcut for themselves.
- **Private:** everything happens on your Mac. PixelMe makes no network requests.

## Keys

Start or stop measuring from any app with **⌃⌥M** (change it in Settings → Shortcuts). While measuring:

| Key | Action |
| --- | --- |
| Move the pointer | Distances to the nearest edges |
| Drag · right-drag or ⌘-drag | Draw an area that snaps to the object · exactly as drawn |
| Hold Space or ⇧ while drawing | Move the box |
| Drag inside / drag a handle | Move / resize the selected area (⇧ keeps proportions) |
| G · Tab · Click | Guide tool · switch direction · place a guide |
| Drag a guide | Move it; it snaps to the nearest edge |
| Hold ⇧ | Crosshair with loupe |
| H · V | Keep the horizontal · vertical line on screen |
| [ · ] | Less · more edge tolerance (the keys right of P on your layout) |
| ← → ↑ ↓ | Nudge the selection by 1 pt (⇧ for 10 pt) |
| ⌘C | Copy the size |
| C · S | Copy · save a picture of the selected area (hold ⌥ to flip the margin) |
| ⌫ · ⌘⌫ | Delete the selection · clear everything |
| ? | Hide or show the key tips |
| Esc | Step back: drag, guide tool, selection, then close |

The full list, with a search field, is in the menu bar: **Keyboard Shortcuts…**

## Install and build

Requires **macOS 14 or later** and the Swift toolchain that ships with Xcode 16 or later.

```bash
scripts/bundle-app.sh      # builds build/PixelMe.app
open build/PixelMe.app
```

PixelMe needs **Screen Recording** access (System Settings → Privacy & Security) to see what's on screen. macOS asks the first time you measure.

> Builds made without a signing certificate are signed ad hoc, and macOS treats each rebuild as a new app: grant Screen Recording again after rebuilding (if PixelMe isn't listed, add `build/PixelMe.app` with **+**), then choose **Reopen PixelMe**.

## Development

```bash
swift build                                        # everything
swift test                                         # the PixelMeCore test suite
swift run PixelMeGallery replica/design/gallery.png  # every overlay element on light, dark and busy backgrounds
swift run PixelMeShowcase docs/images              # the pictures in this README
```

| Module | What's in it |
| --- | --- |
| `PixelMeCore` | Pure logic, no UI: edge scanning (brightness and colour), object and guide snapping, the overlay state machine, area geometry, saved session, design tokens. Fully unit-tested. |
| `PixelMeUI` | Core Graphics drawing for every overlay element: lines, areas, handles, guides, labels, loupe, key tips. |
| `PixelMe` | The app: menu bar, ScreenCaptureKit capture, overlay windows, settings, shortcuts, permissions. |
| `PixelMeGallery`, `PixelMeShowcase` | Render the overlay elements to PNG, for design checks and documentation. |

Design tokens live in `replica/design/tokens.json`; regenerate the Swift, CSS and Tailwind outputs with `python3 replica/design/gen_tokens.py`. Diagnostics go to `~/Library/Logs/PixelMe/PixelMe.log`.

## License

Copyright © 2026 Rafael Rojas

PixelMe is free software: you can redistribute it and/or modify it under the terms of the **GNU Affero General Public License** as published by the Free Software Foundation, either **version 3** of the License, or (at your option) **any later version**.

PixelMe is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the [GNU Affero General Public License](LICENSE) for more details.

SPDX-License-Identifier: `AGPL-3.0-or-later`

Third-party: [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) by Sindre Sorhus, MIT License.
