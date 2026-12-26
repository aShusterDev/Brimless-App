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
    targets: [
        .executableTarget(
            name: "Brimless",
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
