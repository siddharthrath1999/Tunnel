// Tunnel: a free, open-source video player for Apple Silicon Macs.
import AppKit

AskPass.runIfAsked() // (started by macOS's ssh, for an instant)
setvbuf(stdout, nil, _IOLBF, 0)
// The checks run copies with an identity of their own. Opened by anything but a test, such a copy
// would use the viewer's own library, so it goes away at once.
if Bundle.main.bundleIdentifier?.hasPrefix("app.tunnel.Tunnel.") == true, ProcessInfo.processInfo.environment["TUNNEL_SELFTEST"] == nil { exit(0) }
MainActor.assumeIsolated {
    let application = NSApplication.shared
    let delegate = AppDelegate()
    application.delegate = delegate // held weakly by AppKit
    application.setActivationPolicy(SelfTest.inCorner ? .accessory : .regular)
    withExtendedLifetime(delegate) { application.run() }
}
