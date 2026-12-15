import AppKit
import IPadSwitchCore

/// Public CoreGraphics side of Sidecar: find the display, un-mirror it, place it.
enum SidecarScreen {
    /// Finds the Sidecar display among online displays, including a mirrored one
    /// (NSScreen hides mirrored displays). Sidecar reports vendor 'aapl', model 'iPad' (seen on macOS 27.3).
    static func displayID() -> CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(16, &ids, &count) == .success else { return nil }
        return ids.prefix(Int(count)).first { CGDisplayModelNumber($0) == 0x6950_6164 } // 'iPad'
    }

    static func currentPlacement() -> Placement? {
        guard let id = displayID() else { return nil }
        return Placement(current: CGDisplayBounds(id), main: CGDisplayBounds(CGMainDisplayID()))
    }

    /// Turns mirroring off (if the iPad came up as a mirror) and moves it to `placement`.
    /// Returns an error message, or nil on success / nothing to do.
    @discardableResult
    static func arrange(_ placement: Placement) -> String? {
        guard let id = displayID() else { return nil }
        let main = CGMainDisplayID()
        let mirrored = CGDisplayMirrorsDisplay(id) != kCGNullDirectDisplay || CGDisplayMirrorsDisplay(main) == id
        let bounds = CGDisplayBounds(id)
        let target = placement.origin(main: CGDisplayBounds(main), side: bounds.size)
        guard mirrored || bounds.origin != target else { return nil }

        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success else { return "Could not change display arrangement." }
        if mirrored {
            CGConfigureDisplayMirrorOfDisplay(config, id, kCGNullDirectDisplay)
            CGConfigureDisplayMirrorOfDisplay(config, main, kCGNullDirectDisplay)
        }
        CGConfigureDisplayOrigin(config, id, Int32(target.x), Int32(target.y))
        guard CGCompleteDisplayConfiguration(config, .permanently) == .success else {
            CGCancelDisplayConfiguration(config)
            return "Could not change display arrangement."
        }
        return nil
    }
}
