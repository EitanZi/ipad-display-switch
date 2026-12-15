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
