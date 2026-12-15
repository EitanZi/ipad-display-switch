import CoreGraphics

/// Where the Sidecar display sits relative to the main display (global display coordinates, y grows down).
public enum Placement: String, CaseIterable, Sendable {
    case left, right, below

    public func origin(main: CGRect, side: CGSize) -> CGPoint {
        switch self {
        case .left: CGPoint(x: main.minX - side.width, y: (main.midY - side.height / 2).rounded())
        case .right: CGPoint(x: main.maxX, y: (main.midY - side.height / 2).rounded())
        case .below: CGPoint(x: (main.midX - side.width / 2).rounded(), y: main.maxY)
        }
    }

    /// Classifies an existing arrangement, so the menu can show what macOS chose.
    public init?(current: CGRect, main: CGRect) {
        if current.maxX <= main.minX { self = .left }
        else if current.minX >= main.maxX { self = .right }
        else if current.minY >= main.maxY { self = .below }
        else { return nil }
    }
}

/// Frame for a window moved onto `screen` (global top-left coordinates):
/// centered, shrunk to fit, and kept below the menu bar.
public func fitWindow(_ size: CGSize, in screen: CGRect, menuBar: CGFloat = 40, margin: CGFloat = 20) -> CGRect {
    let w = min(size.width, screen.width - 2 * margin)
    let h = min(size.height, screen.height - menuBar - margin)
    let x = (screen.midX - w / 2).rounded()
    let y = (screen.minY + menuBar + (screen.height - menuBar - h) / 2).rounded()
    return CGRect(x: x, y: y, width: w, height: h)
}
