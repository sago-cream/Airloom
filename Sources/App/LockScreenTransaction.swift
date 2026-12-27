import Foundation

/// A pending record means the last change did not commit. Keep all rollback
/// inputs until recovery itself commits, so a second interruption is retryable.
struct LockScreenTransaction {
    let videos: URL
    let store: URL
    let support: URL
    let readModule: () throws -> Data?
    let writeModule: (Data?) throws -> Void

    private struct Snapshot: Codable {
        let slot: String
        let index: Data
        let replacementIndex: Data
        let state: Data?
        let settings: Data?
        let module: Data?
        let replacementModule: Data?
    }

    private let fm = FileManager.default
    private var pending: URL { support.appendingPathComponent("pending-lock-change.json") }
    var needsRecovery: Bool { fm.fileExists(atPath: pending.path) }
    private var backup: URL { support.appendingPathComponent("pending-lock-movie.mov") }
    private var state: URL { support.appendingPathComponent("lock-screen.json") }
    private var settings: URL { support.appendingPathComponent("settings.json") }

    private func movie(_ slot: String) throws -> URL {
        guard UUID(uuidString: slot) != nil else { throw CocoaError(.fileReadCorruptFile) }
        return videos.appendingPathComponent(slot + ".mov")
    }

    private func read(_ url: URL) throws -> Data? {
        do { return try Data(contentsOf: url) }
        catch CocoaError.fileReadNoSuchFile { return nil }
    }

    private func restore(_ data: Data?, to url: URL) throws {
        guard try read(url) != data else { return }
        if let data { try data.write(to: url, options: .atomic) }
        else { try fm.removeItem(at: url) }
    }

    func recover() throws {
        guard let data = try read(pending) else { return }
        let snapshot = try JSONDecoder().decode(Snapshot.self, from: data)
        let target = try movie(snapshot.slot)
        let temp = videos.appendingPathComponent(UUID().uuidString + ".tmp")
        try fm.copyItem(at: backup, to: temp)
        defer { try? fm.removeItem(at: temp) }
        _ = try fm.replaceItemAt(target, withItemAt: temp)
        // System Settings may have changed the wallpaper or saver since the
        // interruption. Undo only values still owned by this transaction.
        if try read(store) == snapshot.replacementIndex {
            try restore(snapshot.index, to: store)
        }
        try restore(snapshot.state, to: state)
        try restore(snapshot.settings, to: settings)
        let current = try readModule()
        if current != snapshot.module && sameModule(current, snapshot.replacementModule) {
            try writeModule(snapshot.module)
        }
        try finish()
    }

    private func sameModule(_ lhs: Data?, _ rhs: Data?) -> Bool {
        if lhs == rhs { return true }
        guard let lhs, let rhs,
              let a = try? PropertyListSerialization.propertyList(from: lhs, format: nil) as? NSDictionary,
              let b = try? PropertyListSerialization.propertyList(from: rhs, format: nil) as? NSDictionary else { return false }
        return a.isEqual(b)
    }

    private func finish() throws {
        try fm.removeItem(at: pending)
        try? fm.removeItem(at: backup)
    }

    func perform(slot: String, index: Data, replacementIndex: Data, replacementModule: Data?,
                 change: () throws -> Void) throws {
        guard try read(pending) == nil, try read(store) == index else { throw CocoaError(.fileWriteFileExists) }
        let snapshot = try Snapshot(slot: slot, index: index, replacementIndex: replacementIndex,
                                    state: read(state), settings: read(settings), module: readModule(),
                                    replacementModule: replacementModule)
        if fm.fileExists(atPath: backup.path) { try fm.removeItem(at: backup) }
        try fm.copyItem(at: movie(slot), to: backup)
        do {
            try JSONEncoder().encode(snapshot).write(to: pending, options: .atomic)
        } catch {
            try? fm.removeItem(at: backup)
            throw error
        }
        do {
            try change()
            try finish()
        } catch {
            try recover()
            throw error
        }
    }
}
