import Foundation

struct PlaybackTimeline {
    var mediaSeconds: Double
    var hostSeconds: Double
    var rate: Double
    var duration: Double

    func position(at host: Double) -> Double {
        guard duration.isFinite, duration > 0 else { return 0 }
        let elapsed = max(0, host - hostSeconds)
        let position = max(0, mediaSeconds + elapsed * rate)
        return position.truncatingRemainder(dividingBy: duration)
    }
}

/// Ignore superseded callbacks and bound retries when AVFoundation cancels
/// either the seek or preroll. Ordinary playback can still start without preroll.
struct PlaybackPreparation {
    enum Outcome { case stale, retry, ready, fallback }
    private(set) var generation = 0
    private var retried = false

    mutating func reset() {
        generation += 1
        retried = false
    }

    mutating func complete(_ attempt: Int, succeeded: Bool) -> Outcome {
        guard generation == attempt else { return .stale }
        if succeeded { return .ready }
        if retried { return .fallback }
        retried = true
        generation += 1
        return .retry
    }
}
