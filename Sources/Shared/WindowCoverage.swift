import Foundation
import CoreGraphics

enum WindowCoverage {
    /// Subtract opaque rectangles without double-counting overlaps.
    static func isCovered(_ desktop: CGRect, by windows: [CGRect]) -> Bool {
        guard desktop.width > 0, desktop.height > 0 else { return false }
        // A maximized window may be behind several smaller windows.
        // Bound the scan so early tiled coverage stays cheap on busy desktops.
        if windows.prefix(16).contains(where: { $0.contains(desktop) }) { return true }

        var remaining = [desktop]
        var next = [CGRect]()
        for window in windows where desktop.intersects(window) {
            next.removeAll(keepingCapacity: true)
            for rectangle in remaining {
                let overlap = rectangle.intersection(window)
                guard !overlap.isNull, !overlap.isEmpty else {
                    next.append(rectangle)
                    continue
                }
                if overlap.minY > rectangle.minY {
                    next.append(CGRect(x: rectangle.minX, y: rectangle.minY,
                                       width: rectangle.width, height: overlap.minY - rectangle.minY))
                }
                if overlap.maxY < rectangle.maxY {
                    next.append(CGRect(x: rectangle.minX, y: overlap.maxY,
                                       width: rectangle.width, height: rectangle.maxY - overlap.maxY))
                }
                if overlap.minX > rectangle.minX {
                    next.append(CGRect(x: rectangle.minX, y: overlap.minY,
                                       width: overlap.minX - rectangle.minX, height: overlap.height))
                }
                if overlap.maxX < rectangle.maxX {
                    next.append(CGRect(x: overlap.maxX, y: overlap.minY,
                                       width: rectangle.maxX - overlap.maxX, height: overlap.height))
                }
            }
            swap(&remaining, &next)
            if remaining.isEmpty { return true }
        }
        let uncoveredArea = remaining.reduce(0) { $0 + $1.width * $1.height }
        // Ignore thin resize borders and rounded corners around an otherwise covered desktop.
        return uncoveredArea / (desktop.width * desktop.height) < 0.005
    }
}
