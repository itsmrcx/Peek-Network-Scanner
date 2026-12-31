// swift-tools-version: 5.9
import PackageDescription

// The scanner's platform-independent brain is also buildable as a Swift package.
// That lets `swift test` exercise it on a Mac without Xcode; the iOS app itself lives in Peek.xcodeproj.
let package = Package(
    name: "PeekCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "PeekCore", targets: ["PeekCore"]),
        .executable(name: "PeekProbe", targets: ["PeekProbe"])
    ],
    targets: [
        .target(name: "PeekCore", path: "Peek/Core"),
        .testTarget(name: "PeekCoreTests", dependencies: ["PeekCore"], path: "PeekTests"),
        .executableTarget(name: "PeekProbe", dependencies: ["PeekCore"], path: "Tools/PeekProbe")
    ]
)
