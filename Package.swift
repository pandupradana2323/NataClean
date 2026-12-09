// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "NataClean",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "NataClean", targets: ["NataCleanApp"])
    ],
    targets: [
        .target(
            name: "NataCleanCore",
            path: "Sources/NataCleanCore"
        ),
        .executableTarget(
            name: "NataCleanApp",
            dependencies: ["NataCleanCore"],
            path: "Sources/NataCleanApp"
        ),
        .testTarget(
            name: "NataCleanCoreTests",
            dependencies: ["NataCleanCore"],
            path: "Tests/NataCleanCoreTests"
        )
    ]
)
