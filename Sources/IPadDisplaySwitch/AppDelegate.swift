import AppKit
import IPadSwitchCore
import OSLog
import ServiceManagement

private let log = Logger(subsystem: "com.eitanzi.ipad-display-switch", category: "mode")

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private enum Key { static let mode = "mode", keep = "keepAfterWake", placement = "placement", device = "deviceID", openOnIPad = "openAppsOnIPad", mainMode = "mainModeWithIPad",
        hotkeyCode = "hotkeyKeyCode", hotkeyMods = "hotkeyModifiers" }
    private static let wakeWindow: TimeInterval = 90   // system drops Sidecar ~8 s after wake (measured)
    private static let displaysURL = URL(string: "x-apple.systempreferences:com.apple.Displays-Settings.extension")!

    private let defaults = UserDefaults.standard
    private let backend = SidecarCoreBackend()
    private lazy var reconciler = Reconciler(backend: backend)
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var hotkey: Hotkey?
    private let recorder = HotkeyRecorder()

    private var task: Task<Void, Never>?
    private var lastError: String?
    private var wakeUntil = Date.distantPast
    private var sidecarPresent = false
    private var waitTimer: Timer?

    private var mode: Mode {
        get { Mode(rawValue: defaults.string(forKey: Key.mode) ?? "") ?? .universalControl }
        set { defaults.set(newValue.rawValue, forKey: Key.mode) }
    }
    private var keepAfterWake: Bool {
        get { defaults.object(forKey: Key.keep) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.keep) }
    }
    private var placement: Placement {
        get { Placement(rawValue: defaults.string(forKey: Key.placement) ?? "") ?? .below }
        set { defaults.set(newValue.rawValue, forKey: Key.placement) }
    }
    private var openOnIPad: Bool {
        get { defaults.bool(forKey: Key.openOnIPad) }
        set { defaults.set(newValue, forKey: Key.openOnIPad) }
    }
    private var storedHotkey: HotkeyCombo {
        get {
            guard defaults.object(forKey: Key.hotkeyCode) != nil else { return .default }
            return HotkeyCombo(keyCode: UInt32(defaults.integer(forKey: Key.hotkeyCode)),
                               modifiers: UInt32(defaults.integer(forKey: Key.hotkeyMods)))
        }
        set {
            defaults.set(Int(newValue.keyCode), forKey: Key.hotkeyCode)
            defaults.set(Int(newValue.modifiers), forKey: Key.hotkeyMods)
        }
    }
    private var deviceID: String? {
        get { defaults.string(forKey: Key.device) }
        set { defaults.set(newValue, forKey: Key.device) }
    }

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        hotkey = Hotkey(combo: storedHotkey) { [weak self] in
            MainActor.assumeIsolated { self?.setMode(self?.mode == .sidecar ? .universalControl : .sidecar, user: true) }
        }

        let ws = NSWorkspace.shared.notificationCenter
        // Sidecar may drop as the Mac or its screens go to sleep: that is the system, not the user.
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    log.notice("\(name.rawValue, privacy: .public): opening wake window")
                    self?.wakeUntil = Date().addingTimeInterval(Self.wakeWindow)
                }
            }
        }
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.didWake() }
            }
        }
        ws.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated {
                guard let self, self.openOnIPad, self.mode == .sidecar, let app else { return }
                WindowMover.appLaunched(app)
            }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.screensChanged() }
        }

        sidecarPresent = SidecarScreen.displayID() != nil
        if defaults.string(forKey: Key.mode) == nil { mode = sidecarPresent ? .sidecar : .universalControl }
        updateIcon()
        didWake() // at login the iPad may show up late: treat launch like a wake
    }

    // MARK: - Mode switching

    private func setMode(_ newMode: Mode, user: Bool) {
        mode = newMode
        stopWaiting()
        reconcile(user: user)
    }

    private func reconcile(user: Bool) {
        task?.cancel()
        lastError = nil
        task = Task { [weak self] in
            guard let self else { return }
            self.updateIcon()
            let out = await self.reconciler.apply(self.mode, preferredID: self.deviceID)
            guard !Task.isCancelled else { return }
            self.task = nil
            log.notice("reconcile \(self.mode.rawValue, privacy: .public) user=\(user): \(String(describing: out), privacy: .public)")
            switch out {
            case .done(let id):
                if let id { self.deviceID = id }
                if self.mode == .sidecar { self.arrangeSidecar() }
            case .failed(let message):
                self.lastError = message
                if user { self.showFailure(message) }
            }
            self.updateIcon()
        }
        updateIcon()
    }

    private func didWake() {
        log.notice("wake/unlock/launch: mode=\(self.mode.rawValue, privacy: .public)")
        wakeUntil = Date().addingTimeInterval(Self.wakeWindow)
        guard mode == .sidecar, keepAfterWake else { return }
        reconcile(user: false)
        // Safety net in case the post-wake drop fires no screen-change event.
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(20))
            guard let self, self.task == nil, self.mode == .sidecar, self.keepAfterWake, SidecarScreen.displayID() == nil else { return }
            self.reconcile(user: false)
        }
    }

    private func screensChanged() {
        let present = SidecarScreen.displayID() != nil
        defer { sidecarPresent = present }
        if present {
            if mode == .sidecar { arrangeSidecar() }
            stopWaiting()
            updateIcon()
            return
        }
        guard sidecarPresent, mode == .sidecar, task == nil else { updateIcon(); return }
        let inWindow = Date() < wakeUntil
        Task { [weak self] in
            guard let self else { return }
            let nearby = await self.backend.devices().contains { $0.id == self.deviceID }
            let action = dropAction(inWakeWindow: inWindow, keepAfterWake: self.keepAfterWake, iPadNearby: nearby)
            log.notice("sidecar dropped: inWindow=\(inWindow) nearby=\(nearby) -> \(String(describing: action), privacy: .public)")
            switch action {
            case .reconnect: self.reconcile(user: false)
            case .adoptUniversalControl: self.mode = .universalControl
            case .waitForIPad: self.startWaiting()
            }
            self.updateIcon()
        }
    }

    /// iPad went away while in Sidecar mode: try again every 30 s until it returns.
    private func startWaiting() {
        lastError = "Waiting for the iPad to come back…"
        waitTimer?.invalidate()
        waitTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.task == nil else { return }
                if self.mode != .sidecar || SidecarScreen.displayID() != nil { self.stopWaiting() } else { self.reconcile(user: false) }
            }
        }
    }

    private func stopWaiting() { waitTimer?.invalidate(); waitTimer = nil }

    // MARK: - UI

    private func updateIcon() {
        let (symbol, tip): (String, String) =
            task != nil ? ("arrow.triangle.2.circlepath", "Switching…")
            : lastError != nil ? ("exclamationmark.triangle", lastError!)
            : mode == .sidecar ? ("macbook.and.ipad", "iPad: extended display (Sidecar)")
            : ("ipad.landscape", "iPad: Universal Control")
        statusItem.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tip)
        statusItem.button?.toolTip = tip
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let connected = SidecarScreen.displayID() != nil
        menu.addItem(disabled(connected ? "Sidecar connected" : "Sidecar not connected", connected ? "checkmark.circle" : "circle.dashed"))
        if let lastError {
            menu.addItem(disabled(lastError, "exclamationmark.triangle"))
            menu.addItem(item("Try Again", #selector(tryAgain), "arrow.clockwise"))
        }
        menu.addItem(.separator())
        menu.addItem(item("Control iPad (Universal Control)", #selector(chooseUC), "ipad.landscape", on: mode == .universalControl))
        menu.addItem(item("Extended Display (Sidecar)", #selector(chooseSidecar), "macbook.and.ipad", on: mode == .sidecar))
        menu.addItem(item("Change Hotkey (\(hotkey?.combo.display ?? ""))…", #selector(changeHotkey), "command"))
        menu.addItem(.separator())

        let actual = SidecarScreen.currentPlacement()
        let position = NSMenu()
        let arrows: [Placement: String] = [.left: "arrow.left.square", .right: "arrow.right.square", .below: "arrow.down.square"]
        for p in Placement.allCases {
            let i = item(p.rawValue.capitalized, #selector(choosePlacement(_:)), arrows[p]!, on: p == placement)
            i.representedObject = p.rawValue
            if connected, actual != p, p == placement { i.title += " (not applied)" }
            position.addItem(i)
        }
        let positionItem = NSMenuItem(title: "iPad Position (Sidecar)", action: nil, keyEquivalent: "")
        positionItem.image = symbol("arrow.up.and.down.and.arrow.left.and.right")
        positionItem.submenu = position
        menu.addItem(positionItem)
        // Universal Control's arrangement is private and opaque; macOS only lets you drag it in Displays.
        menu.addItem(item("Arrange for Universal Control…", #selector(openDisplays), "hand.draw"))
        let openItem = item("Open Apps on iPad When Pointer Is There", #selector(toggleOpenOnIPad), "macwindow.on.rectangle", on: openOnIPad)
        if openOnIPad, !WindowMover.isTrusted { openItem.title += " (needs Accessibility)" }
        menu.addItem(openItem)
        menu.addItem(.separator())
        menu.addItem(item("Launch at Login", #selector(toggleLogin), "sunrise", on: SMAppService.mainApp.status == .enabled))
        menu.addItem(item("Keep Mode After Wake", #selector(toggleKeep), "moon.zzz", on: keepAfterWake))
        menu.addItem(.separator())
        menu.addItem(item("Open Displays Settings…", #selector(openDisplays), "gearshape"))
        menu.addItem(item("Quit", #selector(NSApplication.terminate(_:)), "power", key: "q"))
    }

    private func symbol(_ name: String) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)
    }

    private func item(_ title: String, _ action: Selector, _ icon: String, on: Bool = false, key: String = "") -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = action == #selector(NSApplication.terminate(_:)) ? NSApp : self
        i.image = symbol(icon)
        i.state = on ? .on : .off
        return i
    }

    private func disabled(_ title: String, _ icon: String) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        i.image = symbol(icon)
        i.isEnabled = false
        return i
    }

    @objc private func chooseUC() { setMode(.universalControl, user: true) }
    @objc private func chooseSidecar() { setMode(.sidecar, user: true) }
    @objc private func tryAgain() { reconcile(user: true) }
    @objc private func toggleKeep() { keepAfterWake.toggle() }
    @objc private func toggleOpenOnIPad() {
        openOnIPad.toggle()
        if openOnIPad, !WindowMover.isTrusted { WindowMover.requestPermission() }
    }
    @objc private func openDisplays() { NSWorkspace.shared.open(Self.displaysURL) }

    @objc private func choosePlacement(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let p = Placement(rawValue: raw) else { return }
        placement = p
        arrangeSidecar()
        updateIcon()
    }

    private func arrangeSidecar() {
        // Remember the main display's mode while not mirrored, to restore it after un-mirroring.
        if SidecarScreen.displayID() != nil, !SidecarScreen.isMirrored() { defaults.set(SidecarScreen.mainModeKey(), forKey: Key.mainMode) }
        lastError = SidecarScreen.arrange(placement, restoreMainMode: defaults.string(forKey: Key.mainMode))
    }

    @objc private func changeHotkey() {
        let current = hotkey?.combo ?? storedHotkey
        hotkey?.unregister() // so pressing the current combo is recorded, not executed
        recorder.record(current: current.display) { [weak self] combo in
            guard let self, let hotkey = self.hotkey else { return }
            guard let combo else { hotkey.register(current); return }
            if hotkey.register(combo) {
                self.storedHotkey = combo
            } else {
                hotkey.register(current)
                self.showMessage("\(combo.display) is already used by another app or by macOS. Kept \(current.display).")
            }
        }
    }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
            if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch {
            showFailure("Launch at login: \(error.localizedDescription)")
        }
    }

    private func showMessage(_ message: String) {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = "iPad Display Switch"
        alert.informativeText = message
        alert.runModal()
    }

    private func showFailure(_ message: String) {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = "Could not switch the iPad"
        alert.informativeText = message + "\n\nYou can switch it manually in Displays settings."
        alert.addButton(withTitle: "Open Displays Settings")
        alert.addButton(withTitle: "OK")
        if alert.runModal() == .alertFirstButtonReturn { openDisplays() }
    }
}
