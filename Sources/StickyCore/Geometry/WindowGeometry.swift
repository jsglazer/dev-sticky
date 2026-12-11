/// Platform-neutral rectangle (the shell converts to and from CGRect). Codable for the layout file.
public struct Rect: Equatable, Sendable, Codable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var minX: Double { x }
    public var minY: Double { y }
    public var maxX: Double { x + width }
    public var maxY: Double { y + height }

    public func intersectionArea(with other: Rect) -> Double {
        let w = min(maxX, other.maxX) - max(minX, other.minX)
        let h = min(maxY, other.maxY) - max(minY, other.minY)
        return w > 0 && h > 0 ? w * h : 0
    }

    /// True when `inner` lies wholly inside this rectangle.
    public func contains(_ inner: Rect) -> Bool {
        inner.minX >= minX && inner.minY >= minY && inner.maxX <= maxX && inner.maxY <= maxY
    }
}

/// Where a restored sticky goes (decision D8). Pure: the shell passes the connected screens' visible
/// frames (excluding menu bar and Dock); no AppKit here.
public enum WindowGeometry {
    public static let defaultSize = (width: 260.0, height: 240.0)
    public static let minimumSize = (width: 140.0, height: 80.0)

    /// Fits a saved frame wholly onto a connected screen: the screen it overlaps most, or the first
    /// (main) screen when it overlaps none (its display was disconnected). The size shrinks to fit a
    /// smaller screen (a resolution change) but never below the minimum, then the origin is clamped.
    public static func fit(_ frame: Rect, screens: [Rect]) -> Rect {
        guard let target = bestScreen(for: frame, screens: screens) else { return frame }
        let width = min(max(frame.width, minimumSize.width), target.width)
        let height = min(max(frame.height, minimumSize.height), target.height)
        let x = min(max(frame.x, target.minX), target.maxX - width)
        let y = min(max(frame.y, target.minY), target.maxY - height)
        return Rect(x: x, y: y, width: width, height: height)
    }

    /// A collapsed sticky: just its title bar, pinned to the expanded frame's top edge. The width
    /// never drops below the minimum, so the bar always stays visible and can be expanded again.
    public static func collapsedFrame(expanded: Rect, titleHeight: Double) -> Rect {
        let width = max(expanded.width, minimumSize.width)
        return Rect(x: expanded.x, y: expanded.maxY - titleHeight, width: width, height: titleHeight)
    }

    /// The frame a collapsed bar expands back to: the saved expanded size (at least the minimum),
    /// hanging down from where the bar is now.
    public static func expandedFrame(bar: Rect, expanded: Rect) -> Rect {
        let width = max(expanded.width, minimumSize.width)
        let height = max(expanded.height, minimumSize.height)
        return Rect(x: bar.x, y: bar.maxY - height, width: width, height: height)
    }

    static func bestScreen(for frame: Rect, screens: [Rect]) -> Rect? {
        var best: (screen: Rect, area: Double)?
        for screen in screens {
            let area = screen.intersectionArea(with: frame)
            if area > (best?.area ?? 0) { best = (screen, area) }
        }
        return best?.screen ?? screens.first
    }

    /// A new sticky's frame: cascaded down and right from the top-left of `screen` by `index` steps
    /// (bottom-left origin, as AppKit uses), wrapping before it leaves the screen.
    public static func cascadeFrame(index: Int, screen: Rect, step: Double = 24) -> Rect {
        let width = min(defaultSize.width, screen.width)
        let height = min(defaultSize.height, screen.height)
        let maxSteps = max(1, Int(min((screen.width - width) / step, (screen.height - height) / step)))
        let n = Double(index % maxSteps)
        let frame = Rect(x: screen.minX + 40 + n * step, y: screen.maxY - height - 40 - n * step, width: width, height: height)
        return fit(frame, screens: [screen])
    }
}
