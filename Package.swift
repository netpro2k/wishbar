// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Wishbar",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Wishbar",
            path: "Sources/Wishbar"
        )
    ]
)
