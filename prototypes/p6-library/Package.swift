// swift-tools-version: 6.0
// Prototype 6: a library that keeps everything when drives come and go.
import Foundation
import PackageDescription

let repoRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .appendingPathComponent("../..")
    .standardizedFileURL.path

let package = Package(
    name: "P6Library",
    platforms: [.macOS("26.0")],
    targets: [
        .systemLibrary(name: "CTunnel", path: "Sources/CTunnel"),
        .executableTarget(
            name: "P6Library",
            dependencies: ["CTunnel"],
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [
                .unsafeFlags(["-L", "\(repoRoot)/target/release"]),
                .linkedLibrary("tunnel_capi"),
                .linkedLibrary("z"),
                .linkedLibrary("c++"),     // HarfBuzz, inside libtunnel_capi (libass)
                .linkedLibrary("iconv"),   // libass
                .linkedLibrary("sqlite3"),
                .linkedFramework("CoreText"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("CoreMedia"),
                .linkedFramework("CoreVideo"),
                .linkedFramework("VideoToolbox"),
                .linkedFramework("DiskArbitration"),
            ]
        ),
    ]
)
