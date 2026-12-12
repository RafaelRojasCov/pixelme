/// The app side of licensing: where the record is kept, the provider client,
/// and an observable wrapper for the Licence tab.

#if os(macOS)
import AppKit
import Combine
import PixelMeCore

/// Keeps the licence record in Application Support.
///
/// The plan is the Keychain. Until builds are signed with a real certificate,
/// every rebuild changes the code signature and the Keychain would ask for the
/// login password on each launch, so a file stands in.
struct FileLicenceStore: LicenceStore {
    let url: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PixelMe", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("licence.json")
    }()

    func load() -> LicenceRecord? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return try? d.decode(LicenceRecord.self, from: data)
    }

    func save(_ record: LicenceRecord) {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? e.encode(record) else { return }
        try? data.write(to: url, options: [.atomic])
    }
}

/// Stands in until a payment provider is chosen (Lemon Squeezy, the planned
/// one, closes on 2027-03-31). It answers every key with a clear "not yet".
struct NoProviderLicenceClient: LicenceClient {
    static let message = "Licence keys aren't on sale yet. Your trial keeps working until then."
    func activate(key: String, instanceName: String) async throws -> LicenceGrant { throw LicenceError.rejected(Self.message) }
    func validate(key: String, instanceID: String) async throws -> LicenceGrant { throw LicenceError.unreachable }
    func deactivate(key: String, instanceID: String) async throws {}
}

@MainActor
final class LicenceModel: ObservableObject {
    let manager: LicenceManager
    @Published private(set) var access: LicenceAccess
    @Published private(set) var record: LicenceRecord
    @Published var busy = false
    @Published var message: String?

    init(manager: LicenceManager) {
        self.manager = manager
        access = manager.access
        record = manager.record
    }

    func refresh() {
        access = manager.access
        record = manager.record
    }

    func activate(_ key: String) {
        busy = true
        message = nil
        let name = Host.current().localizedName ?? "Mac"
        Task {
            do {
                try await manager.activate(key: key, instanceName: name)
                message = nil
            } catch let e as LicenceError {
                message = Self.describe(e)
            } catch {
                message = Self.describe(.unreachable)
            }
            busy = false
            refresh()
        }
    }

    func deactivate() {
        busy = true
        Task {
            await manager.deactivate()
            busy = false
            message = nil
            refresh()
        }
    }

    func validateIfDue() {
        Task {
            await manager.validateIfDue()
            refresh()
        }
    }

    static func describe(_ e: LicenceError) -> String {
        switch e {
        case .rejected(let text): return text
        case .seatLimit: return "This key is already in use on every Mac it covers. Deactivate it on one of them first."
        case .unreachable: return "Couldn't reach the licence server. Check your connection and try again."
        }
    }
}
#endif
