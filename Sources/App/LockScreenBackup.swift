import Foundation

struct LockScreenBackup: Codable {
    var slotID: String
    var previousModule: Data?
    var mediaPath: String
    // Older records use the original Index.plist on disk.
    var previousIndex: Data?

    static func read(from url: URL, required: Bool) throws -> Self? {
        do {
            return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
        } catch CocoaError.fileReadNoSuchFile where !required {
            return nil
        }
    }

    // An orphaned backup still needs restoration even if settings lost the slot.
    static func restoreIfPresent(from url: URL, required: Bool, restore: (Self) throws -> Void) throws -> Bool {
        guard let state = try read(from: url, required: required) else { return false }
        try restore(state)
        return true
    }

    static func recording(slotID: String, mediaPath: String, existing: Self?, index: Data, module: Any?) throws -> Self {
        if var existing {
            existing.slotID = slotID
            existing.mediaPath = mediaPath
            return existing
        }
        let previous = try module.map {
            try PropertyListSerialization.data(fromPropertyList: $0, format: .binary, options: 0)
        }
        return Self(slotID: slotID, previousModule: previous, mediaPath: mediaPath, previousIndex: index)
    }
}
