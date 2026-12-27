// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Brimless",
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
        .executableTarget(
            name: "Brimless",
            dependencies: [
                .product(name: "Sparkle", package: "Sparkle")
            ],
            path: "Sources/Brimless",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("IOKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("UserNotifications")
            ]
        )
    ]
)
