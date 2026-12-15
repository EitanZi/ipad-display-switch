import AppKit
import IPadSwitchCore

// Diagnostic CLI: `IPadDisplaySwitch status|sidecar|uc`. Without arguments the menu-bar app starts.
let args = CommandLine.arguments.dropFirst()
if let cmd = args.first, ["status", "sidecar", "uc"].contains(cmd) {
    let backend = SidecarCoreBackend()
    Task {
        print("devices:", await backend.devices())
        print("connected:", await backend.connectedDeviceIDs())
        let mode: Mode? = cmd == "sidecar" ? .sidecar : cmd == "uc" ? .universalControl : nil
        if let mode {
            let start = Date()
            let out = await Reconciler(backend: backend).apply(mode, preferredID: nil)
            print("\(mode):", out, String(format: "(%.1f s)", Date().timeIntervalSince(start)))
            print("connected:", await backend.connectedDeviceIDs())
        }
        exit(0)
    }
    RunLoop.main.run()
}
let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
