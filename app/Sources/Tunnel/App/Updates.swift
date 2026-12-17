// In-app updates (decision D46), through Sparkle (MIT licence). Tunnel > Check for Updates…
// asks at once; on its second launch Tunnel asks once whether to check by itself, about once
// a day (Settings > Privacy changes it later). The list of versions (the appcast) is on Tunnel's
// website, and every update is signed with Tunnel's own key (SUPublicEDKey in Info.plist), so
// only genuine updates install. Nothing about the viewer goes out: Sparkle's system profile
// stays off, and test copies never check unless a test gives them a list (TUNNEL_UPDATE_FEED).
import AppKit
import Sparkle

@MainActor
final class Updates: NSObject, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {
    static let shared = Updates()

    private lazy var controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: self)
    private var started = false

    /// A test's own list of versions (an address on this Mac), instead of the website's. Only a
    /// test copy listens: a copy opened the usual way always asks the website.
    nonisolated static var testFeed: String? {
        let environment = ProcessInfo.processInfo.environment
        return environment["TUNNEL_SELFTEST"] == nil ? nil : environment["TUNNEL_UPDATE_FEED"]
    }
    private static var isTestCopy: Bool { ProcessInfo.processInfo.environment["TUNNEL_SELFTEST"] != nil }

    /// Starts Sparkle once Tunnel has opened. A test copy doesn't, unless a test gives it a list.
    func start() {
        guard !started, !Self.isTestCopy || Self.testFeed != nil else { return }
        started = true
        controller.startUpdater()
    }

    /// Tunnel > Check for Updates…: Sparkle's own window says what it found and offers to install it.
    func checkForUpdates() {
        start()
        guard started else { return }
        controller.checkForUpdates(nil)
    }

    /// Whether Tunnel looks for updates by itself, about once a day.
    var checksAutomatically: Bool {
        get { started && controller.updater.automaticallyChecksForUpdates }
        set {
            start()
            guard started else { return }
            controller.updater.automaticallyChecksForUpdates = newValue
        }
    }

    // MARK: SPUUpdaterDelegate

    nonisolated func feedURLString(for updater: SPUUpdater) -> String? { Self.testFeed }

    /// A test copy isn't reopened after its update: it would open without its test settings,
    /// and so with the viewer's own library.
    nonisolated func updaterShouldRelaunchApplication(_ updater: SPUUpdater) -> Bool { Self.testFeed == nil }

    // MARK: SPUStandardUserDriverDelegate

    nonisolated func standardUserDriverRequestsVersionDisplayer() -> (any SUVersionDisplay)? { VersionNames() }
}

/// Sparkle's window names versions as Tunnel does, "0.1.0 Beta 6", where it would say just
/// "0.1.0" (every beta so far is 0.1.0).
final class VersionNames: NSObject, SUVersionDisplay {
    /// This copy's version, as About shows it.
    static var installed: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let number = info["CFBundleShortVersionString"] as? String ?? "?"
        return [number, info["TunnelReleaseName"] as? String].compactMap { $0 }.joined(separator: " ")
    }

    func formatUpdateVersion(fromUpdate update: SUAppcastItem,
                             andBundleDisplayVersion inOutBundleDisplayVersion: AutoreleasingUnsafeMutablePointer<NSString>,
                             withBundleVersion bundleVersion: String) -> String {
        inOutBundleDisplayVersion.pointee = Self.installed as NSString
        return update.displayVersionString
    }

    func formatBundleDisplayVersion(_ bundleDisplayVersion: String, withBundleVersion bundleVersion: String, matchingUpdate: SUAppcastItem?) -> String {
        Self.installed
    }
}
