// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AITokenBar",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "AITokenBarCore", targets: ["AITokenBarCore"]),
        .executable(name: "AITokenBar", targets: ["AITokenBarApp"])
    ],
    targets: [
        .target(
            name: "AITokenBarCore",
            path: "Sources/AITokenBarCore"
        ),
        .executableTarget(
            name: "AITokenBarApp",
            dependencies: ["AITokenBarCore"],
            path: "Sources/AITokenBarApp"
        ),
        .testTarget(
            name: "AITokenBarCoreTests",
            dependencies: ["AITokenBarCore"],
            path: "Tests/AITokenBarCoreTests",
            exclude: ["Fixtures/README.md"]
        )
    ]
)
