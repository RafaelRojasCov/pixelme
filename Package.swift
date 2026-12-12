// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PixelMe",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "PixelMe", targets: ["PixelMe"]),
        .library(name: "PixelMeCore", targets: ["PixelMeCore"]),
        .library(name: "PixelMeUI", targets: ["PixelMeUI"]),
        .executable(name: "PixelMeGallery", targets: ["PixelMeGallery"]),
        .executable(name: "PixelMeShowcase", targets: ["PixelMeShowcase"])
    ],
    dependencies: [
        // Global hotkeys via Carbon RegisterEventHotKey (no Accessibility permission) + recorder UI. MIT.
        .package(url: "https://github.com/sindresorhus/KeyboardShortcuts", from: "2.0.0")
    ],
    targets: [
        .executableTarget(
            name: "PixelMe",
            dependencies: ["PixelMeCore", "PixelMeUI", "KeyboardShortcuts"],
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
        // README pictures: `swift run PixelMeShowcase docs/images`
        .executableTarget(
            name: "PixelMeShowcase",
            dependencies: ["PixelMeCore", "PixelMeUI"],
            path: "Sources/PixelMeShowcase"
        ),
        .testTarget(
            name: "PixelMeTests",
            dependencies: ["PixelMeCore", "PixelMeUI"],
            path: "Tests/PixelMeTests"
        )
    ]
)
