// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "StoreShots",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../../IkeruCore")],
    targets: [
        .executableTarget(name: "StoreShots", dependencies: ["IkeruCore"], path: "Sources")
    ]
)
