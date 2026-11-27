// swift-tools-version: 6.0
// CreatorStudioCore contains platform-independent business logic of
// Boketta Creator Studio. It depends on Foundation only, so it builds and
// its tests run on macOS, iOS and Linux (CI + local development).
import PackageDescription

let package = Package(
    name: "CreatorStudioCore",
    platforms: [
        .iOS(.v18),
        .macOS(.v14)
    ],
    products: [
        .library(name: "CreatorStudioCore", targets: ["CreatorStudioCore"])
    ],
    targets: [
        .target(
            name: "CreatorStudioCore",
            path: "Sources/CreatorStudioCore"
        ),
        .testTarget(
            name: "CreatorStudioCoreTests",
            dependencies: ["CreatorStudioCore"],
            path: "Tests/CreatorStudioCoreTests"
        )
    ],
    swiftLanguageModes: [.v5]
)
