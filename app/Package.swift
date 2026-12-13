// swift-tools-version: 6.0
// Tunnel, the app. scripts/build-app.sh builds the Rust engine, this package
// and the Tunnel.app bundle around it.
import Foundation
import PackageDescription

let repoRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .appendingPathComponent("..")
    .standardizedFileURL.path

let package = Package(
    name: "Tunnel",
    platforms: [.macOS("26.0")],
    targets: [
        .systemLibrary(name: "CTunnel", path: "Sources/CTunnel"),
        .executableTarget(
            name: "Tunnel",
            dependencies: ["CTunnel"],
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [
                .unsafeFlags(["-L", "\(repoRoot)/target/release"]),
                .linkedLibrary("tunnel_capi"),
                .linkedLibrary("z"),
                .linkedLibrary("c++"),     // HarfBuzz, inside libtunnel_capi (libass)
                .linkedLibrary("iconv"),   // libass
                .linkedLibrary("sqlite3"), // the library
                .linkedFramework("CoreText"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("AVKit"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("CoreMedia"),
                .linkedFramework("CoreVideo"),
                .linkedFramework("VideoToolbox"),
                .linkedFramework("DiskArbitration"),
                .linkedFramework("MediaPlayer"),
            ]
        ),
    ]
)
