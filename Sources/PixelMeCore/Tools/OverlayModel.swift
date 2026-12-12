/// Everything the measuring overlay knows, and how each input changes it.
///
/// A pure state machine: the app feeds it inputs (mouse, keys) plus a way to
/// read pixels, and draws whatever state results. Effects the app must carry
/// out (close the overlay, write the clipboard, show a toast) come back as a
/// list. Action names follow the action catalogue in replica/architecture.md.

import Foundation


public struct MeasureArea: Identifiable, Equatable, Codable, Sendable {
    public var id: UUID
    public var displayID: UInt32
    public var rect: LogicalRect
    /// True when the box was shrunk to an object; false for a raw box.
    public var snapped: Bool
}

public struct MeasureGuide: Identifiable, Equatable, Codable, Sendable {
    public var id: UUID
    public var displayID: UInt32
    public var axis: GuideAxis
    /// x for a vertical guide, y for a horizontal one (global points).
    public var position: Double
}

/// A distance line kept on screen with H or V.
public struct HeldDistance: Identifiable, Equatable, Codable, Sendable {
    public var id: UUID
    public var displayID: UInt32
    /// `.horizontal` is a left-to-right line, `.vertical` a top-to-bottom one.
    public var axis: GuideAxis
    public var start: LogicalPoint
    public var length: Double

    public var end: LogicalPoint {
        axis == .horizontal ? LogicalPoint(x: start.x + length, y: start.y)
                            : LogicalPoint(x: start.x, y: start.y + length)
    }
}

public enum OverlayMode: Equatable, Sendable {
    case measure
    case guide(GuideAxis)
}

public struct AreaDrag: Equatable, Sendable {
    public var start: LogicalPoint
    public var current: LogicalPoint
    /// No snapping: right-drag, or ⌘ held at any point of the drag.
    public var raw: Bool
    /// Space or ⇧ held: the whole box follows the pointer instead of growing.
    public var moving = false

    public var rect: LogicalRect {
        LogicalRect(x: min(start.x, current.x), y: min(start.y, current.y),
                    width: abs(current.x - start.x), height: abs(current.y - start.y))
    }
}

public enum OverlayInput: Sendable {
    case move(LogicalPoint)
    case press(LogicalPoint, raw: Bool)
    case drag(LogicalPoint, raw: Bool)
    case release(LogicalPoint, raw: Bool)
    case holdHorizontal, holdVertical
    case copy, delete, clearAll, escape
    case guideTool, toggleGuideAxis
    case toleranceUp, toleranceDown
    /// Arrow keys: move the selected guide or area (points).
    case nudge(dx: Double, dy: Double)
    /// ⇧ pressed or released: crosshair when idle, keep ratio while resizing, move while drawing.
    case shift(Bool)
    /// Space pressed or released: move the box being drawn.
    case space(Bool)
    /// C copies, S saves a picture of the selected area with its measurements.
    case screenshot(save: Bool)
}

public enum OverlayEffect: Equatable, Sendable {
    case close
    case copy(String)
    case toast(String)
    case toleranceChanged(Tolerance)
    case screenshot(areaID: UUID, save: Bool)
}

/// Where the crosshair's two lines are: each snaps on its own, like a guide.
public struct CrosshairPoint: Equatable, Sendable {
    /// The vertical line (x).
    public var x: GuideSnapper.Result
    /// The horizontal line (y).
    public var y: GuideSnapper.Result
    public var point: LogicalPoint { LogicalPoint(x: x.position, y: y.position) }
    public var snapped: Bool { x.kind != .free || y.kind != .free }
}

/// The selected area being moved or resized.
public struct AreaEdit: Equatable, Sendable {
    public enum Kind: Equatable, Sendable { case move, resize(AreaHandle) }
    public var id: UUID
    public var kind: Kind
    public var start: LogicalPoint
    /// Where the area was before, for Esc.
    public var original: LogicalRect
    public var originalSnapped: Bool
}

/// What a press would do on the selected area, for the pointer.
public enum AreaHover: Equatable, Sendable { case move, resize(AreaHandle) }

/// A placed guide being dragged to a new position.
public struct GuideDrag: Equatable, Sendable {
    public var id: UUID
    /// Where it was before the drag, for Esc.
    public var original: Double
}

/// Reads the captured frame of whichever display a point is on.
public typealias PixelLookup = (LogicalPoint) -> LumaBuffer?

public struct OverlayModel: Equatable, Sendable {
    public var areas: [MeasureArea] = []
    public var guides: [MeasureGuide] = []
    public var held: [HeldDistance] = []
    public var selection: UUID?
    public var mode: OverlayMode = .measure
    public var drag: AreaDrag?
    public var guideDrag: GuideDrag?
    public var areaEdit: AreaEdit?
    public var shift = false
    public var space = false
    /// ⇧ held while nothing is being dragged: crosshair lines through the cursor.
    public var crosshair: Bool { shift && drag == nil && guideDrag == nil && areaEdit == nil }
    /// Where those lines are, snapped to nearby edges (nil when off).
    public var crosshairAt: CrosshairPoint?
    /// The guide a press would grab right now (the pointer shows arrows over it).
    public var hover: UUID?
    /// What a press on the selected area would do right now.
    public var hoverArea: AreaHover?
    public var cursor: LogicalPoint?
    /// Live distance under the cursor (measure mode, not dragging).
    public var distance: DistanceResult?
    /// Where a guide would land if placed now (guide mode).
    public var guidePreview: GuideSnapper.Result?
    public var tolerance: Tolerance
    /// The unit copied numbers are in (the overlay draws labels with the same unit).
    public var unit: MeasureUnit = .points

    /// A press-and-release shorter than this (points) is a click, not a drag.
    public static let clickSlop = 3.0

    public init(tolerance: Tolerance = .medium) {
        self.tolerance = tolerance
    }

    public var isEmpty: Bool { areas.isEmpty && guides.isEmpty && held.isEmpty }

    // MARK: apply

    @discardableResult
    public mutating func apply(_ input: OverlayInput, pixels: PixelLookup) -> [OverlayEffect] {
        switch input {
        case .move(let p):
            cursor = p
            refresh(pixels)
            return []

        case .press(let p, let raw):
            cursor = p
            // Grabbing a placed guide moves it. While placing guides, only one of the
            // same direction can be grabbed, so a new guide can go right next to a crossing one.
            var placingAxis: GuideAxis?
            if case .guide(let a) = mode { placingAxis = a }
            // With the guide tool, hover (refreshed for this point) already says which
            // guide a press grabs, including one sitting where a new guide would land.
            if placingAxis != nil { refresh(pixels) }
            let grabbed = placingAxis != nil
                ? hover.flatMap { id in guides.first { $0.id == id } }
                : guideHit(at: p)
            if let g = grabbed {
                selection = g.id
                guideDrag = GuideDrag(id: g.id, original: g.position)
                distance = nil
                guidePreview = nil
                return []
            }
            if case .guide = mode, let preview = guidePreview {
                let g = MeasureGuide(id: UUID(), displayID: preview.displayID, axis: preview.axis, position: preview.position)
                guides.append(g)
                selection = g.id
                refresh(pixels)
                return []
            }
            // The selected area: a handle resizes it, inside moves it.
            if let id = selection, let a = areas.first(where: { $0.id == id }) {
                let kind: AreaEdit.Kind? = AreaGeometry.handle(at: p, of: a.rect).map { .resize($0) }
                    ?? (a.rect.contains(p) ? .move : nil)
                if let kind {
                    areaEdit = AreaEdit(id: id, kind: kind, start: p, original: a.rect, originalSnapped: a.snapped)
                    distance = nil
                    return []
                }
            }
            drag = AreaDrag(start: p, current: p, raw: raw, moving: space || shift)
            distance = nil
            return []

        case .drag(let p, let raw):
            cursor = p
            if let gd = guideDrag {
                moveGuide(gd.id, to: p, pixels: pixels)
                return []
            }
            if let e = areaEdit {
                editArea(e, to: p)
                return []
            }
            guard var d = drag else { return [] }
            if d.moving {
                d.start.x += p.x - d.current.x
                d.start.y += p.y - d.current.y
            }
            d.current = p
            d.raw = d.raw || raw
            drag = d
            return []

        case .release(let p, let raw):
            cursor = p
            if let gd = guideDrag {
                moveGuide(gd.id, to: p, pixels: pixels)
                guideDrag = nil
                refresh(pixels)
                return []
            }
            if let e = areaEdit {
                editArea(e, to: p)
                areaEdit = nil
                refresh(pixels)
                return []
            }
            guard var d = drag else { refresh(pixels); return [] }
            if d.moving {
                d.start.x += p.x - d.current.x
                d.start.y += p.y - d.current.y
            }
            d.current = p
            d.raw = d.raw || raw
            drag = nil
            let r = d.rect
            if r.size.width < Self.clickSlop && r.size.height < Self.clickSlop {
                selection = hit(at: p)
            } else if let buffer = pixels(LogicalPoint(x: r.midX, y: r.midY)) {
                var rect = r, snapped = false
                if !d.raw, let s = ObjectSnapper.snap(r, in: buffer, tolerance: tolerance) {
                    rect = s
                    snapped = true
                }
                let area = MeasureArea(id: UUID(), displayID: buffer.display.id, rect: rect, snapped: snapped)
                areas.append(area)
                selection = area.id
            }
            refresh(pixels)
            return []

        case .holdHorizontal, .holdVertical:
            guard let r = distance, let buffer = cursor.flatMap(pixels) else { return [] }
            let axis: GuideAxis = (input == .holdHorizontal) ? .horizontal : .vertical
            let h = axis == .horizontal
                ? HeldDistance(id: UUID(), displayID: buffer.display.id, axis: .horizontal,
                               start: LogicalPoint(x: r.left, y: r.cursor.y), length: r.width)
                : HeldDistance(id: UUID(), displayID: buffer.display.id, axis: .vertical,
                               start: LogicalPoint(x: r.cursor.x, y: r.top), length: r.height)
            held.append(h)
            return []

        case .copy:
            guard let text = copyText(pixels) else { return [] }
            return [.copy(text), .toast("Copied \(text) \(unit.suffix)")]

        case .delete:
            guard let id = selection else { return [] }
            areas.removeAll { $0.id == id }
            guides.removeAll { $0.id == id }
            held.removeAll { $0.id == id }
            selection = nil
            refresh(pixels)
            return []

        case .clearAll:
            let had = !isEmpty
            areas = []; guides = []; held = []; selection = nil
            refresh(pixels)
            return had ? [.toast("Cleared")] : []

        case .escape:
            // Layered: drag → guide tool → selection → close.
            if let e = areaEdit {
                if let i = areas.firstIndex(where: { $0.id == e.id }) {
                    areas[i].rect = e.original
                    areas[i].snapped = e.originalSnapped
                }
                areaEdit = nil
                refresh(pixels)
                return []
            }
            if let gd = guideDrag {
                if let i = guides.firstIndex(where: { $0.id == gd.id }) { guides[i].position = gd.original }
                guideDrag = nil
                refresh(pixels)
                return []
            }
            if drag != nil {
                drag = nil
                refresh(pixels)
                return []
            }
            if case .guide = mode {
                mode = .measure
                refresh(pixels)
                return []
            }
            if selection != nil {
                selection = nil
                return []
            }
            return [.close]

        case .guideTool:
            if case .guide = mode { mode = .measure } else { mode = .guide(.vertical) }
            refresh(pixels)
            return []

        case .toggleGuideAxis:
            guard case .guide(let axis) = mode else { return [] }
            mode = .guide(axis == .vertical ? .horizontal : .vertical)
            refresh(pixels)
            return []

        case .nudge(let dx, let dy):
            guard let id = selection else { return [] }
            if let i = guides.firstIndex(where: { $0.id == id }) {
                guides[i].position += guides[i].axis == .vertical ? dx : dy
            } else if let i = areas.firstIndex(where: { $0.id == id }) {
                areas[i].rect.origin.x += dx
                areas[i].rect.origin.y += dy
            }
            return []

        case .shift(let on):
            shift = on
            drag?.moving = on || space
            if let e = areaEdit, let p = cursor { editArea(e, to: p) }   // ratio lock follows ⇧ at once
            refresh(pixels)
            return []

        case .space(let on):
            space = on
            drag?.moving = on || shift
            return []

        case .screenshot(let save):
            guard let id = selection, areas.contains(where: { $0.id == id }) else {
                return [.toast("Select an area first")]
            }
            return [.screenshot(areaID: id, save: save)]

        case .toleranceUp, .toleranceDown:
            let t = input == .toleranceUp ? tolerance.raised : tolerance.lowered
            guard t != tolerance else { return [.toast("Tolerance: \(t.label)")] }
            tolerance = t
            refresh(pixels)
            return [.toleranceChanged(t), .toast("Tolerance: \(t.label)")]
        }
    }

    // MARK: helpers

    /// Recompute what depends on the cursor: live distance or guide preview.
    private mutating func refresh(_ pixels: PixelLookup) {
        distance = nil
        guidePreview = nil
        crosshairAt = nil
        hover = nil
        hoverArea = nil
        guard drag == nil, areaEdit == nil, let p = cursor, let buffer = pixels(p) else { return }
        var placingAxis: GuideAxis?
        if case .guide(let a) = mode { placingAxis = a }
        hover = guideHit(at: p, axis: placingAxis)?.id
        hoverArea = nil
        if hover == nil, placingAxis == nil, let id = selection, let a = areas.first(where: { $0.id == id }) {
            hoverArea = AreaGeometry.handle(at: p, of: a.rect).map { .resize($0) } ?? (a.rect.contains(p) ? .move : nil)
        }
        let edges = EdgeScanner.distances(at: p, in: buffer, tolerance: tolerance)
        if crosshair {
            crosshairAt = CrosshairPoint(
                x: GuideSnapper.snap(axis: .vertical, cursor: p, buffer: buffer, edges: edges, areas: areas, guides: guides),
                y: GuideSnapper.snap(axis: .horizontal, cursor: p, buffer: buffer, edges: edges, areas: areas, guides: guides))
        }
        switch mode {
        case .measure:
            distance = edges.map { DistanceSnapper.clip($0, displayID: buffer.display.id, guides: guides, areas: areas) }
        case .guide(let axis):
            // Over a guide that a click would grab, show that, not a new guide.
            guard hover == nil else { return }
            let preview = GuideSnapper.snap(axis: axis, cursor: p, buffer: buffer, edges: edges,
                                            areas: areas, guides: guides)
            // A new guide would land on one that's already there: offer to move that one
            // instead of stacking a copy on top of it.
            if let there = guides.last(where: { $0.displayID == preview.displayID && $0.axis == axis
                                                && abs($0.position - preview.position) < 0.5 }) {
                hover = there.id
                return
            }
            guidePreview = preview
        }
    }

    private mutating func editArea(_ e: AreaEdit, to p: LogicalPoint) {
        guard let i = areas.firstIndex(where: { $0.id == e.id }) else { return }
        switch e.kind {
        case .move:
            areas[i].rect.origin = LogicalPoint(x: e.original.minX + p.x - e.start.x, y: e.original.minY + p.y - e.start.y)
        case .resize(let h):
            // Keep the grab offset, so the edge doesn't jump to the pointer.
            let anchor = AreaGeometry.handles(for: e.original).first { $0.handle == h }?.at ?? e.start
            let target = LogicalPoint(x: anchor.x + p.x - e.start.x, y: anchor.y + p.y - e.start.y)
            areas[i].rect = AreaGeometry.resize(e.original, handle: h, to: target, keepRatio: shift)
            areas[i].snapped = false
        }
    }

    /// The guide under a press (within 4 pt), last placed first.
    private func guideHit(at p: LogicalPoint, axis: GuideAxis? = nil) -> MeasureGuide? {
        guides.last { (axis == nil || $0.axis == axis) && abs(($0.axis == .vertical ? p.x : p.y) - $0.position) <= 4 }
    }

    /// Put a dragged guide where it would snap near `p`, and show that in the loupe.
    private mutating func moveGuide(_ id: UUID, to p: LogicalPoint, pixels: PixelLookup) {
        guard let i = guides.firstIndex(where: { $0.id == id }), let buffer = pixels(p) else { return }
        let others = guides.filter { $0.id != id }
        let edges = EdgeScanner.distances(at: p, in: buffer, tolerance: tolerance)
        let r = GuideSnapper.snap(axis: guides[i].axis, cursor: p, buffer: buffer, edges: edges, areas: areas, guides: others)
        guides[i].position = r.position
        guides[i].displayID = r.displayID
        guidePreview = r
    }

    /// Topmost item under a click: areas (last drawn first), then guides within 4 pt.
    private func hit(at p: LogicalPoint) -> UUID? {
        if let a = areas.last(where: { $0.rect.contains(p) }) { return a.id }
        let near = guides.filter { abs(($0.axis == .vertical ? p.x : p.y) - $0.position) <= 4 }
        return near.last?.id
    }

    /// Numbers only, in the chosen unit, using the scale of the display they're on.
    private func copyText(_ pixels: PixelLookup) -> String? {
        func units(at p: LogicalPoint) -> UnitDisplay {
            UnitDisplay(unit: unit, scale: pixels(p)?.scale ?? 2)
        }
        if let id = selection, let a = areas.first(where: { $0.id == id }) {
            return units(at: LogicalPoint(x: a.rect.midX, y: a.rect.midY)).size(a.rect.size.width, a.rect.size.height)
        }
        if let r = distance {
            return units(at: r.cursor).size(r.width, r.height)
        }
        return nil
    }
}

extension OverlayInput: Equatable {}

public extension Tolerance {
    var label: String {
        switch self {
        case .zero: return "zero"
        case .low: return "low"
        case .medium: return "medium"
        case .high: return "high"
        case .patterns: return "ignore patterns"
        }
    }
}

/// Numbers as PixelMe shows them: "128", "128.5", never "128.0".
public enum MeasureFormat {
    public static func points(_ v: Double) -> String {
        let r = (v * 10).rounded() / 10
        if r == r.rounded() { return String(Int(r)) }
        let whole = Int(r.rounded(.towardZero))
        let tenth = Int((abs(r - Double(whole)) * 10).rounded())
        return "\(r < 0 && whole == 0 ? "-" : "")\(whole).\(tenth)"
    }
}
