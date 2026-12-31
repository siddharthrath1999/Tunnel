// swift-tools-version: 6.0
import PackageDescription

let package = Package(name: "P9AirPlay", platforms: [.macOS("26.0")], targets: [.executableTarget(name: "P9AirPlay", swiftSettings: [.swiftLanguageMode(.v5)])])
