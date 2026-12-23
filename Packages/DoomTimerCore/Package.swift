// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "DoomTimerCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "DoomTimerCore", targets: ["DoomTimerCore"])],
    targets: [
        .target(name: "DoomTimerCore"),
        .testTarget(name: "DoomTimerCoreTests", dependencies: ["DoomTimerCore"]),
    ]
)
