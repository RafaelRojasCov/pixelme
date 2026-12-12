import XCTest
@testable import PixelMeCore

private let day: TimeInterval = 86_400
private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

private final class MemoryStore: LicenceStore, @unchecked Sendable {
    var saved: LicenceRecord?
    var saves = 0
    func load() -> LicenceRecord? { saved }
    func save(_ record: LicenceRecord) { saved = record; saves += 1 }
}

private final class FakeClient: LicenceClient, @unchecked Sendable {
    var next: Result<LicenceGrant, LicenceError> = .success(LicenceGrant(instanceID: "mac-1", customerEmail: "buyer@example.com"))
    var calls: [String] = []
    func activate(key: String, instanceName: String) async throws -> LicenceGrant { calls.append("activate"); return try next.get() }
    func validate(key: String, instanceID: String) async throws -> LicenceGrant { calls.append("validate"); return try next.get() }
    func deactivate(key: String, instanceID: String) async throws { calls.append("deactivate"); _ = try next.get() }
}

private final class Clock: @unchecked Sendable { var now = t0 }

final class LicencePolicyTests: XCTestCase {

    func testTrialCountsDownThenLocks() {
        let r = LicenceRecord(trialStartedAt: t0)
        XCTAssertEqual(LicencePolicy.access(r, now: t0), .trial(daysLeft: 14))
        XCTAssertEqual(LicencePolicy.access(r, now: t0 + 13.9 * day), .trial(daysLeft: 1))
        XCTAssertEqual(LicencePolicy.access(r, now: t0 + 14 * day), .locked(reason: .trialOver))
    }

    func testClockSetBackwardsDoesNotExtendTheTrialPastItsStart() {
        let r = LicenceRecord(trialStartedAt: t0)
        XCTAssertEqual(LicencePolicy.access(r, now: t0 - 30 * day), .trial(daysLeft: 14))
    }

    func testActiveLicenceRidesOutAnOutage() {
        var r = LicenceRecord(trialStartedAt: t0)
        r.status = .active; r.key = "K"; r.instanceID = "I"; r.lastValidatedAt = t0
        XCTAssertEqual(LicencePolicy.access(r, now: t0 + 6 * day), .licensed)
        XCTAssertFalse(LicencePolicy.needsValidation(r, now: t0 + 6 * day))
        XCTAssertTrue(LicencePolicy.needsValidation(r, now: t0 + 8 * day))
        XCTAssertEqual(LicencePolicy.access(r, now: t0 + 8 * day), .grace(daysLeft: 22))
        XCTAssertEqual(LicencePolicy.access(r, now: t0 + 30 * day), .locked(reason: .offlineTooLong))
        XCTAssertFalse(LicencePolicy.access(r, now: t0 + 30 * day).canMeasure)
    }
}

final class LicenceManagerTests: XCTestCase {

    private func make() -> (LicenceManager, FakeClient, MemoryStore, Clock) {
        let c = FakeClient(), s = MemoryStore(), clock = Clock()
        return (LicenceManager(client: c, store: s, now: { clock.now }), c, s, clock)
    }

    func testFirstLaunchStartsTheTrialOnce() {
        let (m, _, s, clock) = make()
        XCTAssertEqual(m.access, .trial(daysLeft: 14))
        clock.now = t0 + 3 * day
        let again = LicenceManager(client: FakeClient(), store: s, now: { clock.now })
        XCTAssertEqual(again.record.trialStartedAt, t0, "relaunching must not restart the trial")
        XCTAssertEqual(again.access, .trial(daysLeft: 11))
    }

    func testActivateStoresTheGrant() async throws {
        let (m, c, s, _) = make()
        try await m.activate(key: "  KEY-1 \n", instanceName: "Mac")
        XCTAssertEqual(m.access, .licensed)
        XCTAssertEqual(s.saved?.key, "KEY-1")
        XCTAssertEqual(s.saved?.instanceID, "mac-1")
        XCTAssertEqual(c.calls, ["activate"])
    }

    func testReenteringTheSameKeyDoesNotUseAnotherSeat() async throws {
        let (m, c, _, _) = make()
        try await m.activate(key: "KEY-1", instanceName: "Mac")
        try await m.activate(key: "KEY-1", instanceName: "Mac")
        XCTAssertEqual(c.calls, ["activate", "validate"])
    }

    func testRejectedKeyLeavesTheTrialAlone() async {
        let (m, c, _, _) = make()
        c.next = .failure(.seatLimit)
        do { try await m.activate(key: "KEY-1", instanceName: "Mac"); XCTFail("should throw") }
        catch { XCTAssertEqual(error as? LicenceError, .seatLimit) }
        XCTAssertEqual(m.access, .trial(daysLeft: 14))
    }

    func testOutageDuringRevalidationKeepsTheLicence() async throws {
        let (m, c, _, clock) = make()
        try await m.activate(key: "KEY-1", instanceName: "Mac")
        clock.now = t0 + 8 * day
        c.next = .failure(.unreachable)
        await m.validateIfDue()
        XCTAssertEqual(m.record.status, .active)
        XCTAssertEqual(m.access, .grace(daysLeft: 22))
        c.next = .success(LicenceGrant(instanceID: "mac-1", customerEmail: nil))
        await m.validateIfDue()
        XCTAssertEqual(m.access, .licensed)
        XCTAssertEqual(m.record.customerEmail, "buyer@example.com", "a missing email doesn't erase the known one")
    }

    func testServerRejectionLocks() async throws {
        let (m, c, _, clock) = make()
        try await m.activate(key: "KEY-1", instanceName: "Mac")
        clock.now = t0 + 8 * day
        c.next = .failure(.rejected("This key was refunded."))
        await m.validateIfDue()
        XCTAssertEqual(m.access, .locked(reason: .keyRejected))
        XCTAssertEqual(m.record.problem, "This key was refunded.")
    }

    func testDeactivateWorksOffline() async throws {
        let (m, c, _, _) = make()
        try await m.activate(key: "KEY-1", instanceName: "Mac")
        c.next = .failure(.unreachable)
        await m.deactivate()
        XCTAssertNil(m.record.key)
        XCTAssertEqual(m.record.trialStartedAt, t0, "deactivating doesn't hand out a fresh trial")
        XCTAssertEqual(m.access, .trial(daysLeft: 14))
    }
}
