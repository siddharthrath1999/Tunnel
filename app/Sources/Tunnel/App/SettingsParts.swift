// What the settings pages are built from (D116): a page that always scrolls and shows when there's more below,
// groups of rows, a row with its explanation right under its name, and rows that belong to the switch above them.
import SwiftUI

/// A page: its name, a line about it, and its groups. As wide as reads well, whatever the window's size.
struct SettingsScroll<Content: View>: View {
    let title: String
    var about: String?
    @ViewBuilder let content: Content
    @State private var more = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(.system(size: 26, weight: .bold)).accessibilityAddTraits(.isHeader)
                    if let about { Text(about).font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                }
                .padding(.leading, 2)
                content
            }
            .frame(maxWidth: 640, alignment: .leading)
            .padding(EdgeInsets(top: 6, leading: 30, bottom: 34, trailing: 30))
            .frame(maxWidth: .infinity)
        }
        .onScrollGeometryChange(for: Bool.self) { $0.contentSize.height - $0.visibleRect.maxY > 14 } action: { _, now in more = now }
        // (A page cut off at a row's edge can look finished: the last rows fade while there's more.)
        .overlay(alignment: .bottom) {
            LinearGradient(colors: [Color.settingsPage.opacity(0), .settingsPage], startPoint: .top, endPoint: .bottom)
                .frame(height: 46).opacity(more ? 1 : 0).allowsHitTesting(false).animation(.easeOut(duration: 0.18), value: more)
        }
        .background(Color.settingsPage.ignoresSafeArea())
    }
}

extension Color {
    static let settingsPage = Color(red: 19 / 255, green: 19 / 255, blue: 22 / 255)
}

extension ContainerValues {
    /// The row belongs to the one above it: no line between them.
    @Entry var belongsAbove = false
}

/// Rows on one card, with a line between them, under a heading.
struct SettingsGroup<Content: View>: View {
    var title: String?
    var note: String?
    @ViewBuilder let content: Content

    init(_ title: String? = nil, note: String? = nil, @ViewBuilder content: () -> Content) {
        (self.title, self.note, self.content) = (title, note, content())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if let title { Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.62)).padding(.leading, 2).accessibilityAddTraits(.isHeader) }
            SettingsRows { content }
                .background(.white.opacity(0.055), in: shape)
                .clipShape(shape)
                .overlay(shape.strokeBorder(.white.opacity(0.07)))
            if let note { SettingsNote(note).padding(.horizontal, 2) }
        }
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 14, style: .continuous) }
}

private struct SettingsRows<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            Group(subviews: content) { rows in
                ForEach(rows) { row in
                    if row.id != rows.first?.id, !row.containerValues.belongsAbove { Rectangle().fill(.white.opacity(0.07)).frame(height: 1).padding(.leading, 16) }
                    row
                }
            }
        }
    }
}

/// Choices that only mean something while the switch above them is on: set in under it, on a line that hangs from it,
/// and folded away while it's off.
struct SettingsUnder<Content: View>: View {
    let on: Bool
    @ViewBuilder let content: Content
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        VStack(spacing: 0) {
            if on {
                SettingsRows { content }
                    .padding(.leading, 18)
                    .overlay(alignment: .leading) { Capsule().fill(Color.lamp.opacity(0.55)).frame(width: 2).padding(.leading, 18).padding(.vertical, 5) }
                    .padding(.bottom, 7)
                    .transition(still ? .opacity : .opacity.combined(with: .move(edge: .top)))
            }
        }
        .clipped()
        .animation(still ? nil : .snappy(duration: 0.24), value: on)
        .containerValue(\.belongsAbove, true)
    }
}

/// One setting: its name, what it does in a line of its own, and its control on the right.
struct SettingsRow<Control: View>: View {
    let title: String
    var detail: String?
    var waiting = false
    @ViewBuilder let control: Control

    init(_ title: String, _ detail: String? = nil, waiting: Bool = false, @ViewBuilder control: () -> Control) {
        (self.title, self.detail, self.waiting, self.control) = (title, detail, waiting, control())
    }

    var body: some View {
        HStack(spacing: 0) {
            SettingsWords(title: title, detail: detail)
            Spacer(minLength: 18)
            if waiting { ProgressView().controlSize(.small).padding(.trailing, 12) }
            control.fixedSize()
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .frame(minHeight: 46)
    }
}

struct SettingsWords: View {
    let title: String
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 14))
            if let detail { Text(detail).font(.system(size: 12)).foregroundStyle(.secondary) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// A setting that's on or off.
struct SettingsSwitch: View {
    let title: String
    var detail: String?
    @Binding var on: Bool

    init(_ title: String, _ detail: String? = nil, on: Binding<Bool>) { (self.title, self.detail, _on) = (title, detail, on) }

    var body: some View {
        SettingsRow(title, detail) {
            Toggle(title, isOn: $on).labelsHidden().toggleStyle(.switch).controlSize(.small).tint(.lamp).accessibilityHint(detail ?? "")
        }
    }
}

/// A row that leads somewhere: another page of Settings, or the viewer's browser.
struct SettingsLink: View {
    let title: String
    var detail: String?
    var state: String?
    var outside = false
    let go: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: go) {
            HStack(spacing: 10) {
                SettingsWords(title: title, detail: detail)
                Spacer(minLength: 8)
                if let state { Text(state).font(.system(size: 13)).foregroundStyle(.secondary).fixedSize() }
                Image(systemName: outside ? "arrow.up.right" : "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
            .background(.white.opacity(hovering ? 0.05 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// A line of small print under a group.
struct SettingsNote: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
}

/// Something that needs the viewer.
struct SettingsWarning: View {
    let text: String
    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle.fill").font(.system(size: 13)).foregroundStyle(Color.lamp).fixedSize(horizontal: false, vertical: true)
    }
}
