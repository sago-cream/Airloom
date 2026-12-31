import Foundation
import CryptoKit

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
        // Absent in journals written before movie ownership was recorded.
        let replacementDigest: Data?
        var legacyMovieRestored: Bool?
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

    private func digest(_ url: URL) throws -> Data {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hash = SHA256()
        while let bytes = try handle.read(upToCount: 1024 * 1024), !bytes.isEmpty {
            hash.update(data: bytes)
        }
        return Data(hash.finalize())
    }

    // Compare whole wallpaper entries, never individual fields inside a choice.
    // An unrelated edit in one space must not strand our changes in the others.
    private func rollbackIndex(_ snapshot: Snapshot) throws {
        guard let current = try read(store), current != snapshot.index else { return }
        if current == snapshot.replacementIndex {
            try restore(snapshot.index, to: store)
            return
        }
        typealias Store = [String: Any]
        func decode(_ data: Data) throws -> Store {
            guard let value = try PropertyListSerialization.propertyList(from: data, format: nil) as? Store
            else { throw CocoaError(.fileReadCorruptFile) }
            return value
        }
        func merge(_ old: Store, _ written: Store, _ live: Store, at level: String) -> Store {
            var result = live
            for key in Set(old.keys).union(written.keys) {
                let child: String?
                switch (level, key) {
                case ("root", "Spaces"): child = "spaces"
                case ("spaces", _): child = "space"
                case ("root", "Displays"), ("space", "Displays"): child = "displays"
                case ("root", "SystemDefault"), ("root", "AllSpacesAndDisplays"),
                     ("space", "Default"), ("displays", _): child = nil
                default: continue
                }
                if let child {
                    if let a = old[key] as? Store, let b = written[key] as? Store, let c = live[key] as? Store {
                        result[key] = merge(a, b, c, at: child)
                    }
                } else if (live[key] as? NSObject)?.isEqual(written[key]) == true ||
                          (live[key] == nil && written[key] == nil) {
                    result[key] = old[key]
                }
            }
            return result
        }
        let live = try decode(current)
        let result = try merge(decode(snapshot.index), decode(snapshot.replacementIndex), live, at: "root")
        guard !(result as NSDictionary).isEqual(live) else { return }
        let data = try PropertyListSerialization.data(fromPropertyList: result, format: .binary, options: 0)
        guard try read(store) == current else { throw CocoaError(.fileWriteFileExists) }
        try data.write(to: store, options: .atomic)
    }

    // These files are staging copies only. The journal uses an independent
    // backup, even if the process exits halfway through a copy or export.
    var stagedMovie: URL { support.appendingPathComponent("pending-lock-staged.mov") }

    private func discardStage(_ url: URL) throws {
        guard fm.fileExists(atPath: url.path) else { return }
        guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw CocoaError(.fileWriteFileExists)
        }
        try fm.removeItem(at: url)
    }

    func recover() throws {
        try discardStage(stagedMovie)
        guard let data = try read(pending) else { return }
        var snapshot = try JSONDecoder().decode(Snapshot.self, from: data)
        let target = try movie(snapshot.slot)
        // A fixed private staging path is reclaimable after a second crash.
        let temp = support.appendingPathComponent("pending-lock-restore.tmp")
        try discardStage(temp)
        defer { try? fm.removeItem(at: temp) }
        if snapshot.replacementDigest != nil || snapshot.legacyMovieRestored != true {
            try fm.copyItem(at: backup, to: temp)
            if try ownsMovie(target, expected: snapshot.replacementDigest) {
                _ = try fm.replaceItemAt(target, withItemAt: temp)
                // Legacy records cannot distinguish a later user movie on retry.
                // Checkpoint this step before any subsequent rollback can fail.
                if snapshot.replacementDigest == nil {
                    snapshot.legacyMovieRestored = true
                    try JSONEncoder().encode(snapshot).write(to: pending, options: .atomic)
                }
            }
        }
        try rollbackIndex(snapshot)
        try restore(snapshot.state, to: state)
        try restore(snapshot.settings, to: settings)
        let current = try readModule()
        if current != snapshot.module && sameModule(current, snapshot.replacementModule) {
            try writeModule(snapshot.module)
        }
        try finish()
    }

    private func ownsMovie(_ target: URL, expected: Data?) throws -> Bool {
        // Legacy journals predate fingerprints and must remain recoverable.
        guard let expected else { return true }
        do {
            let attributes = try fm.attributesOfItem(atPath: target.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular else {
                throw CocoaError(.fileReadUnknown)
            }
            let matches = try digest(target) == expected
            let after = try fm.attributesOfItem(atPath: target.path)
            guard (attributes as NSDictionary).isEqual(after) else { throw CocoaError(.fileReadUnknown) }
            return matches
        } catch CocoaError.fileReadNoSuchFile {
            return false
        }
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

    func perform(slot: String, replacementMovie: URL, index: Data, replacementIndex: Data, replacementModule: Data?,
                 change: () throws -> Void) throws {
        guard try read(pending) == nil, try read(store) == index else { throw CocoaError(.fileWriteFileExists) }
        let snapshot = try Snapshot(slot: slot, index: index, replacementIndex: replacementIndex,
                                    state: read(state), settings: read(settings), module: readModule(),
                                    replacementModule: replacementModule, replacementDigest: digest(replacementMovie))
        if fm.fileExists(atPath: backup.path) { try fm.removeItem(at: backup) }
        try fm.copyItem(at: movie(slot), to: backup)
        do {
            // Hashing and copying a long movie can outlast a System Settings edit.
            guard try read(store) == index else { throw CocoaError(.fileWriteFileExists) }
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
