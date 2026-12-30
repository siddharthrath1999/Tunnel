// In-app updates (decisions D46 and D73), through Sparkle (MIT licence). With the viewer's yes, Tunnel
// looks for a new version about once a day, downloads it quietly, and shows one line in the
// library's sidebar: "Relaunch to Update". It never opens a window by itself, so nothing lands on
// a film. Without that yes it can still look and only say so there, or not look at all (Settings >
// Updates); Tunnel > Check for Updates… always asks at once. The list of versions (the appcast) is
// on Tunnel's website, and every update is signed with Tunnel's own key (SUPublicEDKey in
// Info.plist), so only genuine updates install. Nothing about the viewer goes out: Sparkle's
// system profile stays off, and test copies never check unless a test gives them a list
// (TUNNEL_UPDATE_FEED).
import AppKit
import Observation
import Sparkle

/// What the library's sidebar says about updates: at most one line, or the question.
@MainActor @Observable
final class UpdateNews {
    /// A new version that's downloaded and waits for Tunnel to relaunch: "1.5".
    fileprivate(set) var ready: String?
    /// A new version that's out, when Tunnel only looks and doesn't download.
    fileprivate(set) var found: String?
    /// Whether to ask, once, if Tunnel may keep itself up to date.
    fileprivate(set) var asking = false

    /// For looking at the sidebar without a new version: TUNNEL_NEWS=ready, found or asking.
    func pretendForTests(_ asked: String? = nil) {
        guard SelfTest.enabled else { return }
        let wanted = asked ?? ProcessInfo.processInfo.environment["TUNNEL_NEWS"]
        ready = wanted == "ready" ? "1.5" : nil
        found = wanted == "found" ? "1.5" : nil
        asking = wanted == "asking"
    }
}

@MainActor
final class Updates: NSObject, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {
    static let shared = Updates()

    let news = UpdateNews()
    /// Closes the films that are open (each keeps its place). False if the viewer would rather not.
    var closeFilms: () -> Bool = { true }

    private lazy var controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: self)
    private var updater: SPUUpdater { controller.updater }
    private var started = false
    private var install: (() -> Void)?
    /// A new version a look has just found, when Tunnel doesn't download by itself: the sidebar says so once the look is over.
    private var mentioned: String?
    /// The viewer let Tunnel download while a look was under way that wouldn't have: it looks once more after it.
    private var looksAgain = false

    /// A test's own list of versions (an address on this Mac), instead of the website's. Only a
    /// test copy listens: a copy opened the usual way always asks the website.
    nonisolated static var testFeed: String? {
        let environment = ProcessInfo.processInfo.environment
        return environment["TUNNEL_SELFTEST"] == nil ? nil : environment["TUNNEL_UPDATE_FEED"]
    }
    private static var isTestCopy: Bool { ProcessInfo.processInfo.environment["TUNNEL_SELFTEST"] != nil }

    /// Starts Sparkle once Tunnel has opened. A test copy doesn't, unless a test gives it a list.
    func start() {
        if Self.isTestCopy, Self.testFeed == nil { return news.pretendForTests() }
        guard !started else { return }
        started = true
        controller.startUpdater()
        askIfNeeded()
    }

    // MARK: Asking once

    /// Someone who already lets Tunnel look for updates is asked the first time this version opens;
    /// anyone new, the second time they open Tunnel. A no is a no: only Settings changes it later.
    private func askIfNeeded() {
        let looks = UserDefaults.standard.object(forKey: "SUEnableAutomaticChecks") as? Bool // the answer to the old question
        let openedBefore = ViewerMemory.openedBefore
        ViewerMemory.openedBefore = true
        news.asking = Self.shouldAsk(looks: looks, openedBefore: openedBefore, asked: ViewerMemory.askedAboutUpdates,
                                     downloads: updater.automaticallyDownloadsUpdates)
    }

    static func shouldAsk(looks: Bool?, openedBefore: Bool, asked: Bool, downloads: Bool) -> Bool {
        !asked && !downloads && looks != false && (looks == true || openedBefore)
    }

    func answer(_ yes: Bool) {
        ViewerMemory.askedAboutUpdates = true
        news.asking = false
        guard yes else { return }
        updater.automaticallyChecksForUpdates = true
        updater.automaticallyDownloadsUpdates = true
        lookNow()
    }

    /// Gets what's out now, not tomorrow. (Sparkle settles when a look begins whether it will download, and
    /// begins no second one meanwhile.)
    private func lookNow() {
        guard install == nil else { return }
        if updater.sessionInProgress { looksAgain = true } else { updater.checkForUpdatesInBackground() }
    }

    /// For tests: a look is under way.
    var isLooking: Bool { started && updater.sessionInProgress }

    // MARK: What the viewer does

    /// Tunnel > Check for Updates…: Sparkle's own window says what it found and offers to install it.
    /// With an update already downloaded, it's Relaunch to Update instead.
    func checkForUpdates() {
        if install != nil { return relaunch() }
        start()
        guard started else { return }
        controller.checkForUpdates(nil)
    }

    /// Installs the downloaded update and opens Tunnel again. Quitting Tunnel installs it too.
    func relaunch() {
        guard let install, closeFilms() else { return }
        install()
    }

    /// Whether Tunnel looks for updates by itself, about once a day.
    var checksAutomatically: Bool {
        get { started && updater.automaticallyChecksForUpdates }
        set {
            start()
            guard started else { return }
            updater.automaticallyChecksForUpdates = newValue
            settled()
        }
    }

    /// Whether it downloads what it finds, ready for the next relaunch.
    var downloadsAutomatically: Bool {
        get { started && updater.automaticallyDownloadsUpdates }
        set {
            start()
            guard started else { return }
            updater.automaticallyDownloadsUpdates = newValue
            settled()
            if newValue { lookNow() }
        }
    }

    /// Choosing in Settings answers the sidebar's question too.
    private func settled() {
        ViewerMemory.askedAboutUpdates = true
        news.asking = false
    }

    // MARK: SPUUpdaterDelegate

    nonisolated func feedURLString(for updater: SPUUpdater) -> String? { Self.testFeed }

    /// A test copy isn't reopened after its update: it would open without its test settings, and so
    /// with the viewer's own library. (scripts/check-updates.sh updates to a stand-in, which may.)
    nonisolated func updaterShouldRelaunchApplication(_ updater: SPUUpdater) -> Bool {
        Self.testFeed == nil || ProcessInfo.processInfo.environment["TUNNEL_UPDATE_STANDIN"] != nil
    }

    /// Tunnel asks in its own sidebar, not in Sparkle's window.
    nonisolated func updaterShouldPromptForPermissionToCheck(forUpdates updater: SPUUpdater) -> Bool { false }

    /// A look by itself that doesn't download ends as soon as it has found something, and the sidebar says so.
    /// (Left to go on, Sparkle would wait for the viewer to open its window, for days if need be, and a yes to
    /// downloading in the meantime would come to nothing.)
    nonisolated func updater(_ updater: SPUUpdater, shouldProceedWithUpdate updateItem: SUAppcastItem, updateCheck: SPUUpdateCheck) throws {
        guard updateCheck == .updatesInBackground else { return }
        let version = updateItem.displayVersionString
        let goesOn = MainActor.assumeIsolated {
            if self.updater.automaticallyDownloadsUpdates, !looksAgain { return true }
            mentioned = version
            return false
        }
        if !goesOn { throw NSError(domain: "app.tunnel.Tunnel", code: 1, userInfo: [NSLocalizedDescriptionKey: "Tunnel \(version) is out"]) }
    }

    nonisolated func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: (any Error)?) {
        MainActor.assumeIsolated {
            let version = mentioned
            mentioned = nil
            if looksAgain {
                looksAgain = false
                Task {
                    // (Sparkle says a look is over a moment before it would begin another.)
                    for _ in 0..<40 where self.updater.sessionInProgress { try? await Task.sleep(for: .milliseconds(250)) }
                    lookNow()
                }
            } else if let version {
                news.found = version
            }
        }
    }

    /// An update has been downloaded by itself: the sidebar says so, and relaunching installs it.
    nonisolated func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
                             immediateInstallationBlock immediateInstallHandler: @escaping () -> Void) -> Bool {
        let version = item.displayVersionString
        nonisolated(unsafe) let handler = immediateInstallHandler
        MainActor.assumeIsolated {
            install = handler
            news.found = nil
            news.ready = version
        }
        return true
    }

    // MARK: SPUStandardUserDriverDelegate

    nonisolated func standardUserDriverRequestsVersionDisplayer() -> (any SUVersionDisplay)? { VersionNames() }

    /// What Tunnel finds by itself never opens a window: the sidebar has a line for it, and a
    /// click there brings Sparkle's window with what's new.
    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }
    nonisolated func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool { false }

    nonisolated func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        guard !handleShowingUpdate else { return }
        let version = update.displayVersionString
        MainActor.assumeIsolated { news.found = version }
    }

    nonisolated func standardUserDriverWillFinishUpdateSession() {
        MainActor.assumeIsolated { news.found = nil }
    }
}

/// Sparkle's window names versions as Tunnel does, "0.1.0 Beta 6", where it would say just
/// "0.1.0" (every beta so far is 0.1.0).
final class VersionNames: NSObject, SUVersionDisplay {
    /// "1.9" for 1.9.0, as What's New says it.
    static var short: String { installed.hasSuffix(".0") && installed.split(separator: ".").count == 3 ? String(installed.dropLast(2)) : installed }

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
