// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "CleanRay",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "CleanRayCore", targets: ["CleanRayCore"]),
        .executable(name: "CleanRayApp", targets: ["CleanRayApp"]),
    ],
    targets: [
        .target(name: "CleanRayCore"),
        .executableTarget(name: "CleanRayApp", dependencies: ["CleanRayCore"]),
        .testTarget(name: "CleanRayCoreTests", dependencies: ["CleanRayCore"]),
    ]
)
