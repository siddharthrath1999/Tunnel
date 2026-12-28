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
        // Sparkle (MIT licence): in-app updates (decision D46). Its own prebuilt framework, pinned by
        // version and checksum (from Sparkle's Package.swift at that tag); build-app.sh puts it in the app.
        .binaryTarget(
            name: "Sparkle",
            url: "https://github.com/sparkle-project/Sparkle/releases/download/2.11.0/Sparkle-for-Swift-Package-Manager.zip",
            checksum: "f5328479d1cc4474e22ee872b4bba05f1db736490aedf9edfa50cf07f98a6c15"
        ),
        .executableTarget(
            name: "Tunnel",
            dependencies: ["CTunnel", "Sparkle"],
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [
                .unsafeFlags(["-L", "\(repoRoot)/target/release",
                              "-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"]), // Sparkle.framework
                .linkedLibrary("tunnel_capi"),
                .linkedLibrary("z"),
                .linkedLibrary("c++"),     // HarfBuzz, inside libtunnel_capi (libass)
                .linkedLibrary("iconv"),   // libass
                .linkedLibrary("sqlite3"), // the library
                .linkedLibrary("curl"),    // films on FTP servers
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
                .linkedFramework("NetFS"),
                .linkedFramework("MediaPlayer"),
            ]
        ),
    ]
)
