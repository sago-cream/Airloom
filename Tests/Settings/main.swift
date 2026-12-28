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

let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? FileManager.default.removeItem(at: root) }
let directory = root.appendingPathComponent("Media/\(UUID().uuidString)")
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
let movie = directory.appendingPathComponent("Wallpaper.mp4")
let poster = directory.appendingPathComponent("Poster.jpg")
try Data([1]).write(to: movie)
try Data([2]).write(to: poster)
let previous = WallpaperSettings(sourcePath: "old.mp4", mediaPath: movie.path, title: "Old", posterPath: poster.path)
try previous.save(to: file)
do {
    try imported.commitImport(to: file) {
        let duringInstall = try JSONDecoder().decode(WallpaperSettings.self, from: Data(contentsOf: file))
        precondition(duringInstall.mediaPath == previous.mediaPath)
        throw CocoaError(.fileWriteNoPermission)
    }
    fatalError("Expected helper install failure")
} catch CocoaError.fileWriteNoPermission {}
let afterFailure = try JSONDecoder().decode(WallpaperSettings.self, from: Data(contentsOf: file))
precondition(afterFailure.mediaPath == movie.path && FileManager.default.fileExists(atPath: movie.path))
previous.removePreviousMovie(previous, under: root)
precondition(FileManager.default.fileExists(atPath: movie.path))
try imported.commitImport(to: file) {}
imported.removePreviousMovie(previous, under: root)
precondition(!FileManager.default.fileExists(atPath: movie.path))
let still = try Data(contentsOf: poster)
precondition(still == Data([2]))
