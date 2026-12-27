import Foundation

struct WallpaperSettings: Codable {
    static let bundleID = "com.hsi.Torii"
    // Screen-saver hosts can report a container home; user media lives in the account home.
    static let supportURL = URL(fileURLWithPath: NSHomeDirectoryForUser(NSUserName()) ?? NSHomeDirectory())
        .appendingPathComponent("Library/Application Support/Torii", isDirectory: true)
    static let settingsURL = supportURL.appendingPathComponent("settings.json")
    static let posterURL = supportURL.appendingPathComponent("Media/Poster.jpg")

    var sourcePath: String
    var mediaPath: String
    var title: String
    var posterPath: String? = nil
    var pauseWhenCovered: Bool? = true
    var lockScreenSlotID: String? = nil
    var pauseInLowPowerMode = true
    var previousDesktopImages: [String: String] = [:]

    static func load() throws -> WallpaperSettings {
        try JSONDecoder().decode(Self.self, from: Data(contentsOf: settingsURL))
    }

    mutating func saveLockScreenSlot(_ slot: String?, to url: URL = settingsURL) throws {
        var candidate = self
        candidate.lockScreenSlotID = slot
        try candidate.save(to: url)
        self = candidate
    }

    func save(to url: URL = settingsURL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: url, options: .atomic)
    }
}
