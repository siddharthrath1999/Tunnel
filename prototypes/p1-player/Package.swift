// swift-tools-version: 6.0
// Prototype 1: Rust reads the file, Apple's sample-buffer renderers play it.
import Foundation
import PackageDescription

let repoRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .appendingPathComponent("../..")
    .standardizedFileURL.path

let package = Package(
    name: "P1Player",
    platforms: [.macOS("26.0")],
    targets: [
        .systemLibrary(name: "CTunnel", path: "Sources/CTunnel"),
        .executableTarget(
            name: "P1Player",
            dependencies: ["CTunnel"],
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [
                .unsafeFlags(["-L", "\(repoRoot)/target/release"]),
                .linkedLibrary("tunnel_capi"),
                .linkedLibrary("z"),
                .linkedLibrary("c++"),     // HarfBuzz, inside libtunnel_capi (libass)
                .linkedLibrary("iconv"),   // libass
                .linkedFramework("CoreText"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("CoreMedia"),
                .linkedFramework("CoreVideo"),
                .linkedFramework("DiskArbitration"),
                .linkedFramework("VideoToolbox"),
            ]
        ),
    ]
)
