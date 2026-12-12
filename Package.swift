// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PixelMe",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "PixelMe", targets: ["PixelMe"]),
        .library(name: "PixelMeCore", targets: ["PixelMeCore"]),
        .library(name: "PixelMeUI", targets: ["PixelMeUI"]),
        .executable(name: "PixelMeGallery", targets: ["PixelMeGallery"])
    ],
    targets: [
        .executableTarget(
            name: "PixelMe",
            dependencies: ["PixelMeCore"],
            path: "Sources/PixelMe"
        ),
        .target(
            name: "PixelMeCore",
            path: "Sources/PixelMeCore"
        ),
        // Overlay drawing primitives (Core Graphics, macOS only). Specs: replica/design/components.md
        .target(
            name: "PixelMeUI",
            dependencies: ["PixelMeCore"],
            path: "Sources/PixelMeUI"
        ),
        // Design gallery: `swift run PixelMeGallery replica/design/gallery.png`
        .executableTarget(
            name: "PixelMeGallery",
            dependencies: ["PixelMeCore", "PixelMeUI"],
            path: "Sources/PixelMeGallery"
        ),
        .testTarget(
            name: "PixelMeTests",
            dependencies: ["PixelMeCore"],
            path: "Tests/PixelMeTests"
        )
    ]
)
