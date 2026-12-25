// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "WyskrCore",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "WyskrCore", targets: ["WyskrCore"]),
    ],
    targets: [
        .target(name: "WyskrCore"),
        .testTarget(name: "WyskrCoreTests", dependencies: ["WyskrCore"]),
    ]
)
