import XCTest
@testable import PixelMeCore

final class MeasurementSessionTests: XCTestCase {
    private var dir: URL!
    private var store: MeasurementSessionStore!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pixelme-session-\(UUID().uuidString)")
        store = MeasurementSessionStore(url: dir.appendingPathComponent("session.json"))
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    private func sample() -> MeasurementSession {
        MeasurementSession(
            areas: [MeasureArea(id: UUID(), displayID: 1, rect: LogicalRect(x: 1, y: 2, width: 3, height: 4), snapped: true)],
            guides: [MeasureGuide(id: UUID(), displayID: 2, axis: .horizontal, position: 40)],
            held: [HeldDistance(id: UUID(), displayID: 1, axis: .vertical, start: LogicalPoint(x: 5, y: 6), length: 7)])
    }

    func testRoundTrip() throws {
        let s = sample()
        try store.save(s)
        let back = store.load()
        XCTAssertEqual(back.areas, s.areas)
        XCTAssertEqual(back.guides, s.guides)
        XCTAssertEqual(back.held, s.held)
        XCTAssertNotNil(back.savedAt)
    }

    func testMissingDamagedOrNewerFilesGiveAnEmptySession() throws {
        XCTAssertTrue(store.load().isEmpty)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("{ not json".utf8).write(to: store.url)
        XCTAssertTrue(store.load().isEmpty)
        try Data(#"{"version": 2, "areas": [], "guides": [], "held": []}"#.utf8).write(to: store.url)
        XCTAssertTrue(store.load().isEmpty)
    }

    func testDisconnectedDisplaysAreDropped() {
        let kept = sample().keeping(displays: [1])
        XCTAssertEqual(kept.areas.count, 1)
        XCTAssertEqual(kept.held.count, 1)
        XCTAssertTrue(kept.guides.isEmpty)
    }

    func testModelRestore() {
        var m = OverlayModel()
        m.restore(sample())
        XCTAssertEqual(m.areas.count, 1)
        XCTAssertNil(m.selection)
        XCTAssertEqual(m.session.guides.count, 1)
    }
}
