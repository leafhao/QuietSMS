// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "QuietCore", platforms: [.macOS(.v13), .iOS(.v17)],
    targets: [
        .target(name: "QuietCore", path: "Shared"),
        .target(name: "PhoneCore", path: "PhoneCore"),
        .testTarget(name: "QuietCoreTests", dependencies: ["QuietCore", "PhoneCore"], path: "Tests")
    ])
