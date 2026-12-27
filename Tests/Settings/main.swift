import Foundation

let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? FileManager.default.removeItem(at: file) }
var imported = WallpaperSettings(sourcePath: "new.mp4", mediaPath: "new", title: "New", lockScreenSlotID: "old")
imported.pauseWhenCovered = false
try imported.save(to: file)
let original = try Data(contentsOf: file)
do {
    // A regular file cannot be used as the destination directory.
    try imported.saveLockScreenSlot("replacement", to: file.appendingPathComponent("denied"))
    fatalError("Expected a save failure")
} catch {
    let unchanged = try Data(contentsOf: file)
    precondition(unchanged == original && imported.lockScreenSlotID == "old")
}
try imported.saveLockScreenSlot("replacement", to: file)
let saved = try JSONDecoder().decode(WallpaperSettings.self, from: Data(contentsOf: file))
precondition(saved.mediaPath == "new" && saved.lockScreenSlotID == "replacement")
precondition(saved.pauseWhenCovered == false && imported.pauseWhenCovered == false)
imported.pauseWhenCovered = true
try imported.saveLockScreenSlot(nil, to: file)
let disabled = try JSONDecoder().decode(WallpaperSettings.self, from: Data(contentsOf: file))
precondition(disabled.lockScreenSlotID == nil && disabled.pauseWhenCovered == true)
