// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "puggle-browser",
    platforms: [.macOS(.v26)],
    targets: [
        .executableTarget(name: "PuggleBrowser"),
        .testTarget(name: "PuggleBrowserTests", dependencies: ["PuggleBrowser"]),
    ]
)
