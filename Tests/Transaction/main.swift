import Foundation

let fm = FileManager.default
let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try fm.createDirectory(at: root, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: root) }
let id = UUID().uuidString
let files = [id + ".mov", "Index.plist", "lock-screen.json", "settings.json"].map { root.appendingPathComponent($0) }
let old = Data("before".utf8), new = Data("after".utf8)
var module: Data? = old
var denyRollback = false
let change = LockScreenTransaction(videos: root, store: files[1], support: root,
    readModule: { module }, writeModule: {
        if denyRollback { throw CocoaError(.fileWriteNoPermission) }
        module = $0
    })
for file in files { try old.write(to: file) }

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

for failure in 0...files.count {
    do {
        try change.perform(slot: id, index: old, replacementIndex: new, replacementModule: new) { try replace(through: failure) }
        fatalError("Expected write failure")
    } catch CocoaError.fileWriteNoPermission {}
    try check(old)
}

// Recovery must be restartable even if a write fails during rollback.
denyRollback = true
do {
    try change.perform(slot: id, index: old, replacementIndex: new, replacementModule: new) { try replace(through: files.count) }
    fatalError("Expected recovery failure")
} catch CocoaError.fileWriteNoPermission {}
denyRollback = false
let later = Data("external selection".utf8)
try later.write(to: files[1])
module = later
try change.recover()
let preserved = try Data(contentsOf: files[1])
precondition(preserved == later && module == later && !change.needsRecovery)
try old.write(to: files[1])
module = old
try check(old)
try change.perform(slot: id, index: old, replacementIndex: new, replacementModule: new) { try replace(through: files.count + 1) }
try change.recover()
try check(new)
print("Wallpaper transaction tests passed")
