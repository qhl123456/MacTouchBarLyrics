// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MacTouchBarLyrics",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "MacTouchBarLyrics", targets: ["MacTouchBarLyrics"])
    ],
    targets: [
        .target(
            name: "DFRPrivate",
            path: "Sources/DFRPrivate",
            publicHeadersPath: "include"
        ),
        .target(
            name: "TouchBarHelper",
            dependencies: ["DFRPrivate"],
            path: "Sources/TouchBarHelper"
        ),
        .executableTarget(
            name: "MacTouchBarLyrics",
            dependencies: ["TouchBarHelper"],
            path: "Sources/MacTouchBarLyrics"
        )
    ]
)
