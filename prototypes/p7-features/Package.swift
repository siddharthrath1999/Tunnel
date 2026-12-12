// swift-tools-version: 6.0
// Prototype 7: how fast the signature features run on the slowest supported Mac.
import Foundation
import PackageDescription

let repoRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .appendingPathComponent("../..")
    .standardizedFileURL.path

let package = Package(
    name: "P7Features",
    platforms: [.macOS("26.0")],
    targets: [
        .systemLibrary(name: "CTunnel", path: "Sources/CTunnel"),
        .executableTarget(
            name: "P7Features",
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
                .linkedFramework("VideoToolbox"),
                .linkedFramework("Speech"),
            ]
        ),
    ]
)
