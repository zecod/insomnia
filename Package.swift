// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Sahar",
    platforms: [
        .macOS(.v26),
    ],
    targets: [
        .executableTarget(
            name: "Sahar",
            path: "Sources/Sahar",
            swiftSettings: [
                .swiftLanguageMode(.v6),
            ]
        ),
        // Test-only C target. Its constructor points SAHAR_HOME at a temp
        // directory when the test bundle loads, before any test can log.
        .target(
            name: "SaharTestHome",
            path: "Tests/SaharTestHome"
        ),
        .testTarget(
            name: "SaharTests",
            dependencies: ["Sahar", "SaharTestHome"],
            path: "Tests/SaharTests",
            swiftSettings: [
                .swiftLanguageMode(.v6),
            ]
        ),
    ]
)
