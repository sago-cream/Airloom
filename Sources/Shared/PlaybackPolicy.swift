import Foundation

struct PlaybackPolicy {
    var userPaused = false
    var sessionInactive = false
    var screenSleeping = false
    var screenSaverActive = false {
        didSet { sawVisibleDesktop = false }
    }
    private var sawVisibleDesktop = false
    var lowPowerMode = false

    // A saver can stop without delivering its distributed notification. Wait
    // for a visible desktop in an awake session before clearing stale state.
    mutating func reconcileSaver(desktopVisible: Bool, locked: Bool) -> Bool {
        guard screenSaverActive, !sessionInactive, !screenSleeping, !locked, desktopVisible else {
            sawVisibleDesktop = false
            return false
        }
        // A poll can coincide with the initial saver fade.
        guard sawVisibleDesktop else {
            sawVisibleDesktop = true
            return false
        }
        screenSaverActive = false
        return true
    }

    var pauseReason: String? {
        if userPaused { return "Paused" }
        if sessionInactive { return "Session locked" }
        if screenSleeping { return "Display asleep" }
        if screenSaverActive { return "Screen saver active" }
        if lowPowerMode { return "Low Power Mode" }
        return nil
    }

    func shouldAnimate(visible: Bool, nativeLockScreen: Bool, unlockGrace: Bool = false) -> Bool {
        guard !userPaused, !screenSleeping, !lowPowerMode else { return false }
        if sessionInactive || screenSaverActive { return nativeLockScreen }
        return visible || unlockGrace
    }
}
