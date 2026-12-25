// Tunnel: a free, open-source video player for Apple Silicon Macs.
import AppKit

setvbuf(stdout, nil, _IOLBF, 0)
MainActor.assumeIsolated {
    let application = NSApplication.shared
    let delegate = AppDelegate()
    application.delegate = delegate // held weakly by AppKit
    application.setActivationPolicy(SelfTest.inCorner ? .accessory : .regular)
    withExtendedLifetime(delegate) { application.run() }
}
