// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "AppIconGen",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../../IkeruCore")],
    targets: [
        .executableTarget(name: "AppIconGen", dependencies: ["IkeruCore"], path: "Sources")
    ]
)
