/// What PixelMe keeps between launches: the areas, guides and held lines.
///
/// Stored as `Application Support/PixelMe/session.json`, version 1. A file
/// that can't be read, or comes from a newer version, gives an empty session
/// and is left alone (never overwritten until the next save).

import Foundation

public struct MeasurementSession: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version = MeasurementSession.currentVersion
    public var areas: [MeasureArea] = []
    public var guides: [MeasureGuide] = []
    public var held: [HeldDistance] = []
    public var savedAt: Date?

    public init(areas: [MeasureArea] = [], guides: [MeasureGuide] = [], held: [HeldDistance] = [], savedAt: Date? = nil) {
        self.areas = areas
        self.guides = guides
        self.held = held
        self.savedAt = savedAt
    }

    public var isEmpty: Bool { areas.isEmpty && guides.isEmpty && held.isEmpty }

    /// Only what sits on displays that are connected now.
    public func keeping(displays ids: Set<UInt32>) -> MeasurementSession {
        var s = self
        s.areas = areas.filter { ids.contains($0.displayID) }
        s.guides = guides.filter { ids.contains($0.displayID) }
        s.held = held.filter { ids.contains($0.displayID) }
        return s
    }
}

public struct MeasurementSessionStore: Sendable {
    public let url: URL

    public init(url: URL) { self.url = url }

    public static var standard: MeasurementSessionStore {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PixelMe", isDirectory: true)
        return MeasurementSessionStore(url: dir.appendingPathComponent("session.json"))
    }

    public func load() -> MeasurementSession {
        guard let data = try? Data(contentsOf: url) else { return MeasurementSession() }
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        guard let s = try? d.decode(MeasurementSession.self, from: data),
              s.version <= MeasurementSession.currentVersion else { return MeasurementSession() }
        return s
    }

    public func save(_ session: MeasurementSession) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var s = session
        s.version = MeasurementSession.currentVersion
        s.savedAt = Date()
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        try e.encode(s).write(to: url, options: .atomic)
    }

    public func clear() { try? FileManager.default.removeItem(at: url) }
}

public extension OverlayModel {
    var session: MeasurementSession { MeasurementSession(areas: areas, guides: guides, held: held) }

    mutating func restore(_ s: MeasurementSession) {
        areas = s.areas
        guides = s.guides
        held = s.held
        selection = nil
    }
}
