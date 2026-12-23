// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "GitStreak",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "GitStreak", path: "Sources/GitStreak")
    ],
    swiftLanguageModes: [.v5]
)
