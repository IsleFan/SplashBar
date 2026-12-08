// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "SplashBar",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "SplashBar", path: "Sources/SplashBar")
    ]
)
