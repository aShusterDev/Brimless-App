// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Sweep",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Sweep", targets: ["Sweep"])
    ],
    targets: [
        .executableTarget(
            name: "Sweep",
            path: "Sources/Sweep",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI")
            ]
        )
    ]
)
