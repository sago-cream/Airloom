import Foundation

func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else { fatalError(message) }
}

var policy = PlaybackPolicy()
expect(policy.pauseReason == nil, "A fresh session should play")
policy.sessionInactive = true
expect(policy.pauseReason == "Session locked", "The foreground policy must report a locked session")
policy.screenSaverActive = true
policy.sessionInactive = false
expect(policy.pauseReason == "Screen saver active", "Unlocking must not resume underneath an active screen saver")
policy.screenSaverActive = false
policy.screenSleeping = true
expect(policy.pauseReason == "Display asleep", "Sleeping displays must not decode")
policy.screenSleeping = false
policy.userPaused = true
policy.lowPowerMode = true
expect(policy.pauseReason == "Paused", "The user's pause must survive power changes")
policy.lowPowerMode = false
expect(policy.pauseReason == "Paused", "Leaving Low Power Mode must preserve manual pause")
policy.userPaused = false
expect(policy.pauseReason == nil, "Resume only after every pause condition clears")
var warm = PlaybackPolicy()
warm.sessionInactive = true
expect(warm.shouldAnimate(visible: false, nativeLockScreen: true), "Native-lock mode prepares playback behind authentication")
expect(!warm.shouldAnimate(visible: false, nativeLockScreen: false), "Without native lock playback the desktop stays paused")
warm.screenSleeping = true
expect(!warm.shouldAnimate(visible: false, nativeLockScreen: true), "Sleep stops decoding even during a lock")
warm.screenSleeping = false
warm.userPaused = true
expect(!warm.shouldAnimate(visible: true, nativeLockScreen: true), "Manual pause overrides lock preparation")
warm.userPaused = false
warm.lowPowerMode = true
expect(!warm.shouldAnimate(visible: true, nativeLockScreen: true), "Low Power Mode overrides lock preparation")
warm.lowPowerMode = false
warm.sessionInactive = false
expect(!warm.shouldAnimate(visible: false, nativeLockScreen: true), "Covered playback pauses")
expect(warm.shouldAnimate(visible: false, nativeLockScreen: true, unlockGrace: true), "Unlock keeps playback through the login-window fade")
let persisted = Data(#"{"sourcePath":"/a b/input.mp4","mediaPath":"/a b/video.mp4","title":"Video","pauseInLowPowerMode":true,"previousDesktopImages":{}}"#.utf8)
let settings = try JSONDecoder().decode(WallpaperSettings.self, from: persisted)
let roundTrip = try JSONDecoder().decode(WallpaperSettings.self, from: JSONEncoder().encode(settings))
expect(roundTrip.sourcePath == "/a b/input.mp4" && roundTrip.mediaPath == "/a b/video.mp4", "File paths must round trip intact")
print("Playback policy and settings tests passed")
let desktop = CGRect(x: 0, y: 0, width: 1000, height: 800)
expect(WindowCoverage.isCovered(desktop, by: [desktop]), "A maximized window covers the desktop")
expect(!WindowCoverage.isCovered(desktop, by: []), "An empty desktop must animate")
expect(!WindowCoverage.isCovered(desktop, by: [CGRect(x: 0, y: 0, width: 500, height: 800)]), "Partial coverage must keep animation")
expect(WindowCoverage.isCovered(desktop, by: [
    CGRect(x: 0, y: 0, width: 600, height: 800), CGRect(x: 500, y: 0, width: 500, height: 800)
]), "Tiled overlapping windows cover the desktop")
expect(!WindowCoverage.isCovered(desktop, by: [
    CGRect(x: 0, y: 0, width: 700, height: 800), CGRect(x: 0, y: 0, width: 700, height: 800)
]), "Overlaps must not double-count coverage")
expect(!WindowCoverage.isCovered(desktop, by: [CGRect(x: 0, y: 0, width: 1000, height: 700)]), "A visible strip must keep animation")
let adjacent = desktop.offsetBy(dx: desktop.width, dy: 0)
expect(!WindowCoverage.isCovered(desktop, by: [adjacent]), "Another display cannot cover this one")
expect(WindowCoverage.isCovered(desktop, by: [desktop.insetBy(dx: 40, dy: 40), adjacent, desktop]),
       "A maximized window behind floating windows covers the desktop")
expect(!WindowCoverage.isCovered(desktop, by: [desktop.insetBy(dx: 2.5, dy: 0)]),
       "Exactly 0.5 percent uncovered must keep animation")
expect(WindowCoverage.isCovered(desktop, by: [desktop.insetBy(dx: 2, dy: 0)]),
       "Thin borders below the threshold count as covered")
print("Window coverage tests passed")
let before: [String: Any] = ["SystemDefault": ["Type": "original"], "AllSpacesAndDisplays": "$null",
    "Displays": ["display": ["Type": "original"]], "Spaces": ["space": ["Default": ["Type": "original"],
    "Displays": ["display": ["Type": "original"]], "keep": "space metadata"]], "unknown": "preserve"]
let slot = "C7AD3D0A-7EDF-412C-A237-B3C9D27381A1"
let selected = try AerialConfiguration.selecting(slot, in: before)
expect(AerialConfiguration.linkedAssetID(in: selected["SystemDefault"]) == slot, "The native aerial must be selected")
expect(selected["unknown"] as? String == "preserve", "Unknown wallpaper fields must survive")
let selectedSpaces = selected["Spaces"] as! [String: [String: Any]]
expect(selectedSpaces["space"]?["keep"] as? String == "space metadata", "Space metadata must survive")
let restored = AerialConfiguration.restoring(before, in: selected, slotID: slot)
expect((restored["SystemDefault"] as? [String: String])?["Type"] == "original", "Restore must recover the previous wallpaper")
var userChanged = selected
userChanged["SystemDefault"] = ["Type": "user-selected-photo"]
let preserved = AerialConfiguration.restoring(before, in: userChanged, slotID: slot)
expect((preserved["SystemDefault"] as? [String: String])?["Type"] == "user-selected-photo", "Restore must preserve later user choices")
do {
    _ = try AerialConfiguration.selecting("../invalid", in: before)
    fatalError("Invalid asset IDs must be rejected")
} catch {}
print("Native aerial selection and selective restore tests passed")

// A display above and to the left of the primary has negative Quartz coordinates.
let upperLeft = CGRect(x: -1000, y: -800, width: 1000, height: 800)
let leftTile = CGRect(x: -1100, y: -800, width: 600, height: 800)
for gap in [4.75, 5.0, 5.25] {
    let rightTile = CGRect(x: -500 + gap, y: -800, width: 600, height: 800)
    let windows = [leftTile, desktop, rightTile]
    for order in [windows, Array(windows.reversed())] {
        expect(WindowCoverage.isCovered(upperLeft, by: order) == (gap < 5),
               "The uncovered strip on the secondary display is \(gap) points wide")
    }
}

let preferences = WallpaperSettings(sourcePath: "/春/a b.mp4", mediaPath: "/cache/video.mp4", title: "春",
    posterPath: "/cache/poster.jpg", pauseWhenCovered: false, lockScreenSlotID: slot,
    pauseInLowPowerMode: false, previousDesktopImages: ["1": "/one.jpg", "2": "/two.jpg"])
let saved = try JSONDecoder().decode(WallpaperSettings.self, from: JSONEncoder().encode(preferences))
expect(saved.pauseWhenCovered == false && !saved.pauseInLowPowerMode, "Explicit opt-outs must survive a restart")
expect(saved.lockScreenSlotID == slot && saved.posterPath == preferences.posterPath, "Keep the active slot and poster")
expect(saved.previousDesktopImages == preferences.previousDesktopImages, "Keep each display's original wallpaper")

let originals = ["Displays": ["left": ["Type": "left-photo"], "right": ["Type": "right-photo"]]]
var active = try AerialConfiguration.selecting(slot, in: originals)
var displays = active["Displays"] as! [String: Any]
expect(AerialConfiguration.linkedAssetID(in: displays["left"]) == slot, "The secondary display must use the aerial")
displays["right"] = ["Type": "later-photo"]
active["Displays"] = displays
let after = AerialConfiguration.restoring(originals, in: active, slotID: slot)
let photos = after["Displays"] as? [String: [String: String]]
expect(photos?["left"]?["Type"] == "left-photo", "Restore the secondary display's own wallpaper")
expect(photos?["right"]?["Type"] == "later-photo", "Keep a later choice on the other display")
// A user can unlink desktop and idle while leaving our aerial on either side.
let aerial = selected["SystemDefault"] as! [String: Any]
let section = aerial["Linked"] as! [String: Any]
let photo = ["Content": ["Choices": [["Provider": "photo"]]]]
let split: [String: Any] = ["Type": "individual", "Desktop": photo, "Idle": section]
let inverse: [String: Any] = ["Type": "individual", "Desktop": section, "Idle": photo]
let content = section["Content"] as! [String: Any]
let choices = content["Choices"] as! [[String: Any]]
var mixed = aerial
mixed["Linked"] = ["Content": ["Choices": choices + [["Provider": "photo"]]]]
let reconnected: [String: Any] = [
    "Displays": ["left": aerial, "right": split],
    "Spaces": ["new": ["Default": inverse, "Displays": ["right": mixed]]]
]
var expectedReconnect = reconnected
expectedReconnect["Displays"] = ["left": ["Type": "left-photo"], "right": split]
let reconnect = AerialConfiguration.restoring(originals, in: reconnected, slotID: slot)
expect((reconnect as NSDictionary).isEqual(expectedReconnect), "Only the unchanged linked aerial belongs to Airloom")
let duplicate = AerialConfiguration.restoring(originals, in: reconnect, slotID: slot)
expect((duplicate as NSDictionary).isEqual(expectedReconnect), "Repeated restore must preserve the same choices")

print("Multi-display coverage, preferences and restore tests passed")

var missedStop = PlaybackPolicy()
missedStop.screenSaverActive = true
expect(!missedStop.reconcileSaver(desktopVisible: false, locked: false), "An occluded desktop cannot disprove a saver")
expect(!missedStop.reconcileSaver(desktopVisible: true, locked: true), "Do not resume behind the lock")
missedStop.screenSleeping = true
expect(!missedStop.reconcileSaver(desktopVisible: true, locked: false), "Wait until wake")
missedStop.screenSleeping = false
missedStop.userPaused = true
expect(!missedStop.reconcileSaver(desktopVisible: true, locked: false), "A single sample during fade is inconclusive")
expect(missedStop.reconcileSaver(desktopVisible: true, locked: false), "Recover from a missed stop")
expect(!missedStop.shouldAnimate(visible: true, nativeLockScreen: false), "Preserve manual pause")
missedStop.userPaused = false
expect(missedStop.shouldAnimate(visible: true, nativeLockScreen: false), "Recovered desktop can resume")

let enlarged = CGRect(origin: desktop.origin, size: CGSize(width: desktop.width + 200, height: desktop.height))
expect(!WindowCoverage.isCovered(enlarged, by: [desktop]), "A formerly maximized window can expose the resized desktop")

var preparation = PlaybackPreparation()
let cancelled = preparation.generation
expect(preparation.complete(cancelled, succeeded: false) == .retry, "Retry an interrupted seek")
expect(preparation.complete(cancelled, succeeded: true) == .stale, "Ignore superseded completions")
let retry = preparation.generation
expect(preparation.complete(retry, succeeded: false) == .fallback, "Repeated preroll failure must allow ordinary playback")
preparation.reset()
expect(preparation.complete(retry, succeeded: false) == .stale, "Synchronization invalidates earlier retries")
let nextAttempt = preparation.generation
expect(preparation.complete(nextAttempt, succeeded: false) == .retry, "A new load gets a fresh retry")
let successfulRetry = preparation.generation
expect(preparation.complete(successfulRetry, succeeded: true) == .ready, "A successful retry prepares playback")
