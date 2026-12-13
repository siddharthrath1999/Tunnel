// Tunnel > Settings: what goes online (only what the viewer switches on), the
// library's folders, and where to find Tunnel.
import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController: NSWindowController {
    init(library: LibraryModel) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 480),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Settings"
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        let host = NSHostingController(rootView: SettingsView(library: library))
        host.sizingOptions = [.preferredContentSize]
        window.contentViewController = host
        window.center()
        super.init(window: window)
    }

    required init?(coder: NSCoder) { fatalError("not used") }
}

struct SettingsView: View {
    @Bindable var library: LibraryModel

    var body: some View {
        Form {
            Section("Posters and details") {
                Toggle("Fetch posters and details from TMDB", isOn: $library.tmdbOn)
                    .disabled(!library.tmdbAvailable)
                Text("Your own posters and NFO files always come first; TMDB fills in the rest. Tunnel sends only a film's or show's title and year, never file names, folders or what you watch. Nothing from TMDB is kept longer than six months.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if !library.tmdbAvailable {
                    Text("This copy of Tunnel was built without a TMDB key.").font(.callout).foregroundStyle(.secondary)
                }
                if let activity = library.tmdbActivity {
                    HStack(spacing: 8) { ProgressView().controlSize(.small); Text(activity).foregroundStyle(.secondary) }
                }
                TMDBCredit()
                Button("Remove everything from TMDB") { library.forgetTMDB() }
            }
            Section("Library") {
                Button("Add a folder or drive…") { library.chooseFolders() }
                Button("Look through every folder again") { library.refresh() }
            }
            Section("About") {
                LabeledContent("Version", value: [Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
                                                   Bundle.main.object(forInfoDictionaryKey: "TunnelReleaseName") as? String]
                                                   .compactMap { $0 }.joined(separator: " · "))
                Link("Tunnel on GitHub", destination: Links.github)
                Link("Website and install guide", destination: Links.website)
            }
        }
        .formStyle(.grouped)
        .frame(width: 560)
        .fixedSize(horizontal: false, vertical: true)
    }
}
