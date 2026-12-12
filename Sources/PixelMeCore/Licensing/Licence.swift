/// Trial and licence rules, independent of who sells the licence.
///
/// The payment provider is behind `LicenceClient` (activate / validate /
/// deactivate a key on this Mac). Everything else (the 14-day trial, how often
/// to re-check, the grace period when the server can't be reached) is decided
/// here, so the rules are tested once and survive a change of provider.
///
/// One rule overrides the rest: a network failure never takes measuring away
/// from someone who has paid. Only an answer from the server can.

import Foundation

public enum LicenceStatus: String, Codable, Sendable {
    /// No key yet; inside or past the trial (see `LicencePolicy.access`).
    case trial
    /// Key activated on this Mac and confirmed by the server.
    case active
    /// The server said the key is no good (refunded, disabled, expired, unknown).
    case invalid
}

public struct LicenceRecord: Codable, Equatable, Sendable {
    public var status: LicenceStatus = .trial
    public var key: String?
    /// The provider's id for this Mac's activation; needed to validate and to free the seat.
    public var instanceID: String?
    public var customerEmail: String?
    public var lastValidatedAt: Date?
    /// Set once, on first launch.
    public var trialStartedAt: Date
    /// Why the key stopped working, in the user's words, for the Licence tab.
    public var problem: String?

    public init(trialStartedAt: Date) {
        self.trialStartedAt = trialStartedAt
    }
}

/// What the app may do right now.
public enum LicenceAccess: Equatable, Sendable {
    case trial(daysLeft: Int)
    case licensed
    /// Licensed, but the server hasn't been reached for a while; still works.
    case grace(daysLeft: Int)
    /// Measuring is locked until a key is entered.
    case locked(reason: LockReason)

    public enum LockReason: Equatable, Sendable { case trialOver, keyRejected, offlineTooLong }

    public var canMeasure: Bool {
        if case .locked = self { return false }
        return true
    }
}

public enum LicencePolicy {
    public static let trialDays = 14
    public static let revalidateEvery: TimeInterval = 7 * 86_400
    public static let graceDays = 30

    public static func access(_ r: LicenceRecord, now: Date) -> LicenceAccess {
        switch r.status {
        case .trial:
            let left = trialDays - daysBetween(r.trialStartedAt, now)
            return left > 0 ? .trial(daysLeft: left) : .locked(reason: .trialOver)
        case .invalid:
            return .locked(reason: .keyRejected)
        case .active:
            guard let last = r.lastValidatedAt else { return .licensed }
            let since = now.timeIntervalSince(last)
            if since <= revalidateEvery { return .licensed }
            let left = graceDays - daysBetween(last, now)
            return left > 0 ? .grace(daysLeft: left) : .locked(reason: .offlineTooLong)
        }
    }

    /// True when it's time to ask the server again (also on every launch past the interval).
    public static func needsValidation(_ r: LicenceRecord, now: Date) -> Bool {
        guard r.status == .active, r.key != nil else { return false }
        guard let last = r.lastValidatedAt else { return true }
        return now.timeIntervalSince(last) > revalidateEvery
    }

    /// Whole days from `a` to `b`, rounded down; a clock set backwards counts as 0.
    static func daysBetween(_ a: Date, _ b: Date) -> Int {
        max(0, Int(b.timeIntervalSince(a) / 86_400))
    }
}

// MARK: provider

/// What the provider said about a key.
public struct LicenceGrant: Equatable, Sendable {
    public var instanceID: String
    public var customerEmail: String?
    public init(instanceID: String, customerEmail: String?) {
        self.instanceID = instanceID
        self.customerEmail = customerEmail
    }
}

public enum LicenceError: Error, Equatable, Sendable {
    /// The server answered: this key won't work. The message is for the user.
    case rejected(String)
    /// Every seat on this key is in use on other Macs.
    case seatLimit
    /// The server couldn't be reached or answered nonsense. Not the user's fault.
    case unreachable
}

public protocol LicenceClient: Sendable {
    func activate(key: String, instanceName: String) async throws -> LicenceGrant
    func validate(key: String, instanceID: String) async throws -> LicenceGrant
    func deactivate(key: String, instanceID: String) async throws
}

public protocol LicenceStore: Sendable {
    func load() -> LicenceRecord?
    func save(_ record: LicenceRecord)
}

// MARK: manager

/// Applies server answers to the stored record.
public final class LicenceManager: @unchecked Sendable {
    private let client: LicenceClient
    private let store: LicenceStore
    private let now: @Sendable () -> Date
    private let lock = NSLock()
    private var _record: LicenceRecord

    public init(client: LicenceClient, store: LicenceStore, now: @escaping @Sendable () -> Date = { Date() }) {
        self.client = client
        self.store = store
        self.now = now
        if let saved = store.load() {
            _record = saved
        } else {
            _record = LicenceRecord(trialStartedAt: now())
            store.save(_record)
        }
    }

    public var record: LicenceRecord { lock.withLock { _record } }
    public var access: LicenceAccess { LicencePolicy.access(record, now: now()) }

    private func update(_ change: (inout LicenceRecord) -> Void) {
        let r: LicenceRecord = lock.withLock { change(&_record); return _record }
        store.save(r)
    }

    /// Activate a key on this Mac. Reuses this Mac's earlier activation of the same key.
    public func activate(key raw: String, instanceName: String) async throws {
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw LicenceError.rejected("Enter a licence key.") }
        let current = record
        let grant: LicenceGrant
        if current.key == key, let id = current.instanceID {
            grant = try await client.validate(key: key, instanceID: id)
        } else {
            grant = try await client.activate(key: key, instanceName: instanceName)
        }
        let at = now()
        update {
            $0.status = .active
            $0.key = key
            $0.instanceID = grant.instanceID
            $0.customerEmail = grant.customerEmail ?? $0.customerEmail
            $0.lastValidatedAt = at
            $0.problem = nil
        }
    }

    /// Re-check with the server if it's due. Network trouble changes nothing.
    public func validateIfDue() async {
        let r = record
        guard LicencePolicy.needsValidation(r, now: now()), let key = r.key, let id = r.instanceID else { return }
        do {
            let grant = try await client.validate(key: key, instanceID: id)
            let at = now()
            update {
                $0.lastValidatedAt = at
                $0.customerEmail = grant.customerEmail ?? $0.customerEmail
            }
        } catch LicenceError.rejected(let message) {
            update { $0.status = .invalid; $0.problem = message }
        } catch {
            // unreachable or seat trouble on a key already active here: keep working, retry later
        }
    }

    /// Free this Mac's seat. The local licence is removed even if the server can't be reached.
    public func deactivate() async {
        let r = record
        if let key = r.key, let id = r.instanceID {
            try? await client.deactivate(key: key, instanceID: id)
        }
        update {
            $0.status = .trial
            $0.key = nil
            $0.instanceID = nil
            $0.customerEmail = nil
            $0.lastValidatedAt = nil
            $0.problem = nil
        }
    }
}
