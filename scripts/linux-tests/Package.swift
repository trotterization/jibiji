// swift-tools-version: 6.0
import PackageDescription

// Builds the app's non-UI sources against the small stand-ins in Stubs/, so the logic tests run without a Mac.
// `run.sh` links the real sources into Sources/ and Tests/ first; nothing here is part of the app.
let stubs = ["CoreGraphics", "CoreText", "PencilKit", "UIKit", "OSLog", "CryptoKit", "Vision"]
// Optimized even in a debug build: hashing and tracing glyphs is slow otherwise.
let fast: [SwiftSetting] = [.unsafeFlags(["-O"])]
let package = Package(
    name: "JibijiLinuxTests",
    targets: [
        .target(name: "CoreGraphics", path: "Stubs/CoreGraphics", swiftSettings: fast),
        .target(name: "CoreText", dependencies: ["CoreGraphics"], path: "Stubs/CoreText", swiftSettings: fast),
        .target(name: "UIKit", dependencies: ["CoreGraphics", "CoreText"], path: "Stubs/UIKit", swiftSettings: fast),
        .target(name: "PencilKit", dependencies: ["CoreGraphics", "UIKit"], path: "Stubs/PencilKit", swiftSettings: fast),
        .target(name: "OSLog", path: "Stubs/OSLog", swiftSettings: fast),
        .target(name: "CryptoKit", path: "Stubs/CryptoKit", swiftSettings: fast),
        .target(name: "Vision", dependencies: ["CoreGraphics"], path: "Stubs/Vision", swiftSettings: fast),
        .target(name: "JIBIJI", dependencies: stubs.map { .init(stringLiteral: $0) }, path: "Sources/JIBIJI",
                swiftSettings: [.define("DEBUG")] + fast),
        .testTarget(name: "JIBIJITests", dependencies: ["JIBIJI"] + stubs.map { .init(stringLiteral: $0) }, path: "Tests/JIBIJITests"),
    ],
    swiftLanguageModes: [.v6]
)
