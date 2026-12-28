import Foundation

let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? FileManager.default.removeItem(at: file) }
let missing = try LockScreenBackup.read(from: file, required: false)
precondition(missing == nil)
let disabled = try LockScreenBackup.restoreIfPresent(from: file, required: false) { _ in
    fatalError("Already disabled must not write settings")
}
precondition(!disabled, "No change must not trigger a wallpaper service reload")
do {
    _ = try LockScreenBackup.read(from: file, required: true)
    fatalError("Missing active recovery state must stop restoration")
} catch CocoaError.fileReadNoSuchFile {}
try Data("broken".utf8).write(to: file)
do {
    _ = try LockScreenBackup.read(from: file, required: false)
    fatalError("A corrupt backup must not be replaced")
} catch is DecodingError {}

try Data(#"{"slotID":"a","mediaPath":"old"}"#.utf8).write(to: file)
let restored = try LockScreenBackup.restoreIfPresent(from: file, required: false) { state in
    precondition(state.slotID == "a")
}
precondition(restored)
let legacy = try LockScreenBackup.read(from: file, required: true)!
precondition(legacy.previousIndex == nil)

let first = try LockScreenBackup.recording(slotID: "a", mediaPath: "one", existing: nil,
                                           index: Data([1]), module: nil)
try JSONEncoder().encode(first).write(to: file)
let active = try LockScreenBackup.read(from: file, required: true)
let update = try LockScreenBackup.recording(slotID: "b", mediaPath: "two", existing: active,
                                            index: Data([2]), module: ["moduleName": "WallpaperAerialsExtension"])
precondition(update.previousIndex == Data([1]) && update.previousModule == nil)
precondition(update.slotID == "b" && update.mediaPath == "two")
let next = try LockScreenBackup.recording(slotID: "b", mediaPath: "two", existing: nil,
                                          index: Data([3]), module: ["moduleName": "Other"])
precondition(next.previousIndex == Data([3]))
let module = try PropertyListSerialization.propertyList(from: next.previousModule!, format: nil) as? [String: String]
precondition(module?["moduleName"] == "Other")
print("Lock screen recovery tests passed")
