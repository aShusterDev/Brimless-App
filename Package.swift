// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Brimless",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Brimless", targets: ["Brimless"])
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.11.1")
    ],
    targets: [
        .target(
            name: "BrimlessCore",
            dependencies: [
                .product(name: "Sparkle", package: "Sparkle")
            ],
            path: "Sources/Brimless",
            resources: [
                .process("Resources")
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("IOKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("UserNotifications")
            ]
        ),
        .executableTarget(
            name: "Brimless",
            dependencies: ["BrimlessCore"],
            path: "Sources/BrimlessMain"
        ),
        .testTarget(
            name: "BrimlessTests",
            dependencies: ["BrimlessCore"],
            path: "Tests/BrimlessTests"
        )
    ]
)
