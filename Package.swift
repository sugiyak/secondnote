// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "SecondNote",
    platforms: [.macOS(.v26)],
    targets: [
        // Plain logic with no screens, microphones or AI models, so it can be tested quickly.
        .target(name: "Core"),
        .executableTarget(name: "SecondNote", dependencies: ["Core"]),
        .testTarget(name: "CoreTests", dependencies: ["Core"]),
    ]
)
