import Foundation

/// The only place that touches the private SidecarCore framework.
/// Everything is resolved at runtime; if Apple renames something, calls throw
/// `.unsupported` instead of crashing. Expect this file to need attention after
/// major macOS updates.
public final class SidecarCoreBackend: DisplayBackend, @unchecked Sendable {
    private static let frameworkPath = "/System/Library/PrivateFrameworks/SidecarCore.framework/Versions/A/SidecarCore"
    private typealias ConnectFn = @convention(c) (AnyObject, Selector, AnyObject, @escaping @convention(block) (NSError?) -> Void) -> Void

    public init() {}

    @MainActor private func manager() throws -> NSObject {
        guard dlopen(Self.frameworkPath, RTLD_NOW) != nil,
              let cls = NSClassFromString("SidecarDisplayManager") as? NSObject.Type,
              cls.responds(to: NSSelectorFromString("sharedManager")),
              let mgr = cls.perform(NSSelectorFromString("sharedManager"))?.takeUnretainedValue() as? NSObject
        else { throw BackendError.unsupported("Sidecar control is not available on this macOS version.") }
        return mgr
    }

    @MainActor private func rawDevices(_ selector: String) throws -> [NSObject] {
        let mgr = try manager()
        let sel = NSSelectorFromString(selector)
        guard mgr.responds(to: sel) else { throw BackendError.unsupported("SidecarCore: '\(selector)' is missing.") }
        return mgr.perform(sel)?.takeUnretainedValue() as? [NSObject] ?? []
    }

    private static func id(of device: NSObject) -> String {
        let raw = device.value(forKey: "identifier")
        return (raw as? UUID)?.uuidString ?? (raw as? NSUUID)?.uuidString ?? "\(raw ?? device)"
    }

    public func devices() async -> [Device] {
        await MainActor.run {
            ((try? rawDevices("devices")) ?? []).map {
                Device(id: Self.id(of: $0), name: ($0.value(forKey: "name") as? String) ?? "iPad")
            }
        }
    }

    public func connectedDeviceIDs() async -> Set<String> {
        await MainActor.run { Set(((try? rawDevices("connectedDevices")) ?? []).map(Self.id(of:))) }
    }

    public func connect(_ id: String) async throws { try await call("connectToDevice:completion:", id) }
    public func disconnect(_ id: String) async throws { try await call("disconnectFromDevice:completion:", id) }

    /// SidecarCore may never call back (e.g. iPad asleep); prior art waits up to 20 s.
    static let callTimeout: TimeInterval = 20

    private func call(_ selector: String, _ id: String) async throws {
        try await withCheckedThrowingContinuation { (raw: CheckedContinuation<Void, Error>) in
            let cont = OnceContinuation(raw)
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.callTimeout) {
                cont.resume(throwing: BackendError.failed("The iPad did not respond in \(Int(Self.callTimeout)) s. Unlock it and try again."))
            }
            Task { @MainActor in
                do {
                    let mgr = try manager()
                    guard let device = try rawDevices("devices").first(where: { Self.id(of: $0) == id }) else {
                        throw BackendError.failed(Reconciler.notFoundMessage)
                    }
                    let sel = NSSelectorFromString(selector)
                    guard mgr.responds(to: sel), let imp = mgr.method(for: sel) else {
                        throw BackendError.unsupported("SidecarCore: '\(selector)' is missing.")
                    }
                    unsafeBitCast(imp, to: ConnectFn.self)(mgr, sel, device) { error in
                        if let error { cont.resume(throwing: BackendError.failed(error.localizedDescription)) }
                        else { cont.resume() }
                    }
                } catch {
                    cont.resume(throwing: error)
                }
            }
        }
    }
}

/// Resumes the wrapped continuation at most once (callback vs. timeout race).
final class OnceContinuation: @unchecked Sendable {
    private let lock = NSLock()
    private var cont: CheckedContinuation<Void, Error>?
    init(_ cont: CheckedContinuation<Void, Error>) { self.cont = cont }

    func resume(throwing error: Error? = nil) {
        lock.lock(); let c = cont; cont = nil; lock.unlock()
        if let error { c?.resume(throwing: error) } else { c?.resume() }
    }
}
