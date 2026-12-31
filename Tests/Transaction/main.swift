import Foundation

let fm = FileManager.default
let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try fm.createDirectory(at: root, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: root) }
let id = UUID().uuidString
let files = [id + ".mov", "Index.plist", "lock-screen.json", "settings.json"].map { root.appendingPathComponent($0) }
func index(_ first: String, _ second: String) throws -> Data {
    let entries = ["A": first, "B": second]
    let plist: [String: Any] = ["Displays": entries, "Spaces": ["one": ["Displays": entries, "Default": first]]]
    return try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0)
}
let old = try index("before", "before"), new = try index("after", "after")
let staged = root.appendingPathComponent("candidate.mov")
try new.write(to: staged)
var module: Data? = old
var denyRollback = false
let change = LockScreenTransaction(videos: root, store: files[1], support: root,
    readModule: { module }, writeModule: {
        if denyRollback { throw CocoaError(.fileWriteNoPermission) }
        module = $0
    })
for file in files { try old.write(to: file) }
try new.write(to: change.stagedMovie)
try change.recover()
precondition(!fm.fileExists(atPath: change.stagedMovie.path))

func check(_ bytes: Data) throws {
    for file in files {
        let contents = try Data(contentsOf: file)
        precondition(contents == bytes)
    }
    precondition(module == bytes)
}

func replace(through last: Int) throws {
    for (index, file) in files.enumerated() {
        if index == last { throw CocoaError(.fileWriteNoPermission) }
        try new.write(to: file, options: .atomic)
    }
    module = new
    if last == files.count { throw CocoaError(.fileWriteNoPermission) }
}

// Inject a wallpaper change between the initial ownership check and journal creation.
let concurrent = LockScreenTransaction(videos: root, store: files[1], support: root,
    readModule: { try new.write(to: files[1]); return module }, writeModule: { module = $0 })
do {
    try concurrent.perform(slot: id, replacementMovie: staged, index: old, replacementIndex: new, replacementModule: new) {
        fatalError("Must not overwrite a concurrent selection")
    }
    fatalError("Expected a stale index error")
} catch CocoaError.fileWriteFileExists {}
let concurrentSelection = try Data(contentsOf: files[1])
precondition(concurrentSelection == new && !concurrent.needsRecovery)
try old.write(to: files[1])

for failure in 0...files.count {
    do {
        try change.perform(slot: id, replacementMovie: staged, index: old, replacementIndex: new, replacementModule: new) { try replace(through: failure) }
        fatalError("Expected write failure")
    } catch CocoaError.fileWriteNoPermission {}
    try check(old)
}

// Recovery must be restartable even if a write fails during rollback.
denyRollback = true
do {
    try change.perform(slot: id, replacementMovie: staged, index: old, replacementIndex: new, replacementModule: new) { try replace(through: files.count) }
    fatalError("Expected recovery failure")
} catch CocoaError.fileWriteNoPermission {}
denyRollback = false
// An uninspectable movie must leave rollback inputs available for another restart.
try fm.removeItem(at: files[0])
try fm.createDirectory(at: files[0], withIntermediateDirectories: false)
do {
    try change.recover()
    fatalError("Unexpected movie type must not discard recovery inputs")
} catch CocoaError.fileReadUnknown {}
precondition(change.needsRecovery && fm.fileExists(atPath: root.appendingPathComponent("pending-lock-movie.mov").path))
try fm.removeItem(at: files[0])
let later = try index("external", "after")
let externalMovie = Data("user movie".utf8)
try externalMovie.write(to: files[0], options: .atomic)
let interrupted = root.appendingPathComponent("pending-lock-restore.tmp")
try Data("partial".utf8).write(to: interrupted)
try later.write(to: files[1])
module = later
try change.recover()
let preserved = try Data(contentsOf: files[1])
let actual = try PropertyListSerialization.propertyList(from: preserved, format: nil) as! NSDictionary
let expected = try PropertyListSerialization.propertyList(from: index("external", "before"), format: nil) as! NSDictionary
precondition(actual.isEqual(expected) && module == later && !change.needsRecovery)
let movieAfterRestart = try Data(contentsOf: files[0])
precondition(movieAfterRestart == externalMovie && !fm.fileExists(atPath: interrupted.path))
try old.write(to: files[0])
try old.write(to: files[1])
module = old
try check(old)
try change.perform(slot: id, replacementMovie: staged, index: old, replacementIndex: new, replacementModule: new) { try replace(through: files.count + 1) }
try change.recover()
try check(new)
// Existing pending records must still decode and roll back on upgrade.
let legacy: [String: Any] = ["slot": id, "index": old.base64EncodedString(),
                             "replacementIndex": new.base64EncodedString(),
                             "state": old.base64EncodedString(), "settings": old.base64EncodedString(),
                             "module": old.base64EncodedString(), "replacementModule": new.base64EncodedString()]
try old.write(to: root.appendingPathComponent("pending-lock-movie.mov"))
try JSONSerialization.data(withJSONObject: legacy).write(to: root.appendingPathComponent("pending-lock-change.json"))
try change.recover()
try check(old)
// A second restart must not replay an already completed legacy movie restore.
try new.write(to: files[0])
try new.write(to: files[1])
module = new
try old.write(to: root.appendingPathComponent("pending-lock-movie.mov"))
try JSONSerialization.data(withJSONObject: legacy).write(to: root.appendingPathComponent("pending-lock-change.json"))
denyRollback = true
do {
    try change.recover()
    fatalError("Expected legacy module rollback to fail")
} catch CocoaError.fileWriteNoPermission {}
let firstRestore = try Data(contentsOf: files[0])
precondition(firstRestore == old && change.needsRecovery)
denyRollback = false
try externalMovie.write(to: files[0], options: .atomic)
try later.write(to: files[1])
try change.recover()
try change.recover()
let retriedMovie = try Data(contentsOf: files[0])
let retriedIndex = try PropertyListSerialization.propertyList(from: Data(contentsOf: files[1]), format: nil) as! NSDictionary
precondition(retriedIndex.isEqual(expected) && module == old && !change.needsRecovery)
precondition(retriedMovie == externalMovie, "Legacy retry replaced a newer movie")
print("Wallpaper transaction tests passed")
