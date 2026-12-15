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

    static func isMirrored() -> Bool {
        guard let id = displayID() else { return false }
        return CGDisplayMirrorsDisplay(id) != kCGNullDirectDisplay || CGDisplayMirrorsDisplay(CGMainDisplayID()) == id
    }

    /// Identifies the main display's mode, e.g. "2304x1296@4608@60" (points, pixel width, Hz).
    static func mainModeKey() -> String {
        guard let m = CGDisplayCopyDisplayMode(CGMainDisplayID()) else { return "" }
        return "\(m.width)x\(m.height)@\(m.pixelWidth)@\(Int(m.refreshRate.rounded()))"
    }

    private static func mainMode(for key: String) -> CGDisplayMode? {
        let opts = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
        let modes = CGDisplayCopyAllDisplayModes(CGMainDisplayID(), opts) as? [CGDisplayMode] ?? []
        return modes.first { "\($0.width)x\($0.height)@\($0.pixelWidth)@\(Int($0.refreshRate.rounded()))" == key }
    }

    /// Turns mirroring off (if the iPad came up as a mirror) and moves it to `placement`.
    /// Mirroring switches the main display to a shared low resolution, and macOS saves it for the
    /// "main + iPad" set; `restoreMainMode` (the mode seen before mirroring) undoes that.
    /// Returns an error message, or nil on success / nothing to do.
    @discardableResult
    static func arrange(_ placement: Placement, restoreMainMode: String?) -> String? {
        guard let id = displayID() else { return nil }
        let main = CGMainDisplayID()
        let mirrored = isMirrored()
        let bounds = CGDisplayBounds(id)
        let target = placement.origin(main: CGDisplayBounds(main), side: bounds.size)
        guard mirrored || bounds.origin != target else { return nil }

        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success else { return "Could not change display arrangement." }
        if mirrored {
            CGConfigureDisplayMirrorOfDisplay(config, id, kCGNullDirectDisplay)
            CGConfigureDisplayMirrorOfDisplay(config, main, kCGNullDirectDisplay)
            if let key = restoreMainMode, key != mainModeKey(), let mode = mainMode(for: key) {
                CGConfigureDisplayWithDisplayMode(config, main, mode, nil)
            }
        }
        CGConfigureDisplayOrigin(config, id, Int32(target.x), Int32(target.y))
        guard CGCompleteDisplayConfiguration(config, .permanently) == .success else {
            CGCancelDisplayConfiguration(config)
            return "Could not change display arrangement."
        }
        return nil
    }
}
