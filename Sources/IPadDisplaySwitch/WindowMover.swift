import AppKit
import ApplicationServices
import IPadSwitchCore

/// "Open apps on iPad": when an app is launched while the pointer is on the
/// Sidecar display, its first windows are moved there via the Accessibility API.
/// Needs the Accessibility permission (System Settings → Privacy & Security).
@MainActor
enum WindowMover {
    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Shows the system permission prompt if not yet granted.
    static func requestPermission() {
        let key = "AXTrustedCheckOptionPrompt" // kAXTrustedCheckOptionPrompt, as a literal to avoid a Swift 6 global-var warning
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    static func appLaunched(_ app: NSRunningApplication) {
        guard isTrusted, app.processIdentifier != getpid(),
              let id = SidecarScreen.displayID(),
              let sidecarScreen = NSScreen.screens.first(where: { $0.localizedName.localizedCaseInsensitiveContains("Sidecar") }),
              sidecarScreen.frame.contains(NSEvent.mouseLocation)
        else { return }
        let target = CGDisplayBounds(id)
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        // Windows appear asynchronously after launch: watch for 5 s.
        Task {
            var moved = Set<CFHashCode>()
            for _ in 0..<20 {
                for window in windows(of: axApp) where !moved.contains(CFHash(window)) {
                    moved.insert(CFHash(window))
                    move(window, onto: target)
                }
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }

    private static func windows(of app: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success else { return [] }
        return value as? [AXUIElement] ?? []
    }

    private static func move(_ window: AXUIElement, onto screen: CGRect) {
        guard var frame = frame(of: window), !screen.contains(CGPoint(x: frame.midX, y: frame.midY)) else { return }
        frame = fitWindow(frame.size, in: screen)
        var origin = frame.origin, size = frame.size
        // Position first (so the window lands on the iPad), then size, then position again in case resizing nudged it.
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, AXValueCreate(.cgPoint, &origin)!)
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, AXValueCreate(.cgSize, &size)!)
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, AXValueCreate(.cgPoint, &origin)!)
    }

    private static func frame(of window: AXUIElement) -> CGRect? {
        var pos: CFTypeRef?, size: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &pos) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &size) == .success
        else { return nil }
        var p = CGPoint.zero, s = CGSize.zero
        AXValueGetValue(pos as! AXValue, .cgPoint, &p)
        AXValueGetValue(size as! AXValue, .cgSize, &s)
        return CGRect(origin: p, size: s)
    }
}
