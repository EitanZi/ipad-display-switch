// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "IPadDisplaySwitch",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "IPadSwitchCore"),
        .executableTarget(name: "IPadDisplaySwitch", dependencies: ["IPadSwitchCore"]),
        .testTarget(name: "IPadSwitchCoreTests", dependencies: ["IPadSwitchCore"]),
    ]
)
