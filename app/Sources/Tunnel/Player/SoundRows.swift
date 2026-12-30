// Dialogue Boost, Night Mode (D120) and Lip Sync (D121) in the Audio and Subtitles panel, below the film's
// audio tracks. The first two stay as they're set for every film (Preferences.swift); Lip Sync belongs to a
// film or to the speakers (LipSync.swift).
import SwiftUI

extension SoundChoice.Dialogue {
    var title: String {
        switch self {
        case .off: "Off"
        case .medium: "Medium"
        case .high: "High"
        }
    }
}

extension PlayerModel {
    /// What the viewer wants done with every film's sound.
    static var soundChoice: SoundChoice { SoundChoice(dialogue: Preferences.shared.dialogueBoost, night: Preferences.shared.nightMode) }

    /// This film has a sound that plays.
    var hasSound: Bool { audioTracks.contains { $0.id == selectedAudio && $0.enabled } }

    /// Return on Dialogue Boost: one stronger, and off again after the strongest.
    func nextDialogueBoost() {
        let all = SoundChoice.Dialogue.allCases
        Preferences.shared.dialogueBoost = all[(all.firstIndex(of: Preferences.shared.dialogueBoost)! + 1) % all.count]
    }
}

struct SoundRows: View {
    let model: PlayerModel
    private var prefs: Preferences { .shared }

    var body: some View {
        let first = model.audioTracks.count
        VStack(alignment: .leading, spacing: 2) {
            SoundRow(title: "Dialogue Boost", detail: nil, symbol: "person.wave.2.fill", focused: model.menuCursor == MenuSpot(column: .audio, row: first)) {
                HStack(spacing: 4) {
                    ForEach(SoundChoice.Dialogue.allCases, id: \.self) { choice in
                        StrengthChoice(title: choice.title, selected: prefs.dialogueBoost == choice) { prefs.dialogueBoost = choice }
                    }
                }
                .padding(.leading, 26)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Dialogue Boost")
            NightRow(on: prefs.nightMode, focused: model.menuCursor == MenuSpot(column: .audio, row: first + 1)) { prefs.nightMode.toggle() }
            // (There all the time, or the panel would grow and slide its buttons from under the pointer.)
            if model.session.playsAtmos {
                Text("With either on, Dolby Atmos plays as ordinary surround sound.")
                    .font(.system(size: 11.5)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 36).padding(.trailing, 10).padding(.top, 2).padding(.bottom, 4)
            }
            LipSyncRow(model: model, focused: model.menuCursor == MenuSpot(column: .audio, row: model.lipSyncRow),
                       scopeFocused: model.menuCursor == MenuSpot(column: .audio, row: model.lipSyncRow + 1))
        }
        .disabled(!model.hasSound)
        .opacity(model.hasSound ? 1 : 0.45)
        .animation(.easeOut(duration: 0.18), value: PlayerModel.soundChoice)
    }
}

/// A name with its icon, and what there is to choose under it.
private struct SoundRow<Choices: View>: View {
    let title: String
    let detail: String?
    let symbol: String
    let focused: Bool
    @ViewBuilder let choices: Choices

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).frame(width: 16).foregroundStyle(Color.lamp)
                Text(title).font(.system(size: 13.5))
                Spacer(minLength: 0)
            }
            choices
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 9).fill(.white.opacity(focused ? 0.1 : 0)))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.lamp.opacity(focused ? 0.6 : 0), lineWidth: 1))
    }
}

private struct StrengthChoice: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: selected ? .bold : .medium))
                .foregroundStyle(selected ? Color.black.opacity(0.85) : .white)
                .frame(maxWidth: .infinity).frame(height: 26)
                .background(Capsule().fill(selected ? Color.lamp : .white.opacity(hovering ? 0.16 : 0.06)))
                .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
        .onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The sound earlier or later, in steps; what it's at in between, which puts it back in time. Below that, whether
/// it's for this film or for these speakers.
private struct LipSyncRow: View {
    let model: PlayerModel
    let focused: Bool
    let scopeFocused: Bool

    var body: some View {
        let moved = model.lipSync.total
        SoundRow(title: "Lip Sync", detail: nil, symbol: "mouth", focused: focused) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 4) {
                    StepButton(symbol: "minus", label: "Sound earlier", enabled: moved > -LipSync.reach) { model.moveSound(later: false) }
                    StrengthChoice(title: LipSync.words(moved), selected: moved != 0) { model.moveSound(later: nil) }
                        .contentTransition(.numericText(value: moved))
                        .accessibilityLabel(moved == 0 ? "The sound is in time" : "The sound is \(LipSync.words(moved)). Put it back in time")
                    StepButton(symbol: "plus", label: "Sound later", enabled: moved < LipSync.reach) { model.moveSound(later: true) }
                }
                // (One or the other, and always as tall: the buttons stay under the pointer.)
                ZStack(alignment: .leading) {
                    Text("When lips and voices don’t match").font(.system(size: 11)).foregroundStyle(.secondary).fixedSize()
                        .opacity(moved == 0 ? 1 : 0).accessibilityHidden(moved != 0)
                    HStack(spacing: 4) {
                        ForEach(LipSync.Scope.allCases, id: \.self) { scope in
                            ScopeChoice(title: title(scope), selected: model.lipSync.scope == scope, focused: scopeFocused && model.lipSync.scope == scope) { model.keepLipSync(for: scope) }
                        }
                    }
                    .opacity(moved == 0 ? 0 : 1).disabled(moved == 0).accessibilityHidden(moved == 0)
                }
                .frame(height: 20)
            }
            .padding(.leading, 26)
        }
        .animation(.easeOut(duration: 0.18), value: moved == 0)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Lip Sync")
    }

    private func title(_ scope: LipSync.Scope) -> String {
        switch scope {
        case .film: EpisodeNumber.parse(model.url) == nil ? "This film" : "This episode"
        case .speakers: "These speakers"
        }
    }
}

/// − and +: a step for every click, and more while it's held down.
private struct StepButton: View {
    let symbol: String
    let label: String
    let enabled: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white.opacity(enabled ? 1 : 0.35))
                .frame(width: 38, height: 26)
                .background(Capsule().fill(.white.opacity(hovering && enabled ? 0.16 : 0.06)))
                .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
        .buttonRepeatBehavior(.enabled)
        .disabled(!enabled)
        .onHover { hovering = $0 }
        .accessibilityLabel(label)
        .help(label)
    }
}

private struct ScopeChoice: View {
    let title: String
    let selected: Bool
    let focused: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? Color.lamp : .white.opacity(hovering ? 0.9 : 0.6))
                .fixedSize()
                .padding(.horizontal, 8).frame(height: 20)
                .background(Capsule().fill(selected ? Color.lamp.opacity(0.16) : .white.opacity(hovering ? 0.08 : 0)))
                .overlay(Capsule().strokeBorder(Color.lamp.opacity(focused ? 0.8 : 0), lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel("Keep it for \(title.lowercased())")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct NightRow: View {
    let on: Bool
    let focused: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: "moon.fill").font(.system(size: 13, weight: .semibold)).frame(width: 16).foregroundStyle(Color.lamp)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Night Mode").font(.system(size: 13.5))
                    Text("Evens out loud and quiet").font(.system(size: 11)).foregroundStyle(.secondary).fixedSize()
                }
                Spacer(minLength: 0)
                // (Drawn here: macOS's own switch goes grey in a window that isn't in front, as a panel's is.)
                Capsule().fill(on ? Color.lamp : .white.opacity(0.18))
                    .frame(width: 30, height: 18)
                    .overlay(alignment: on ? .trailing : .leading) { Circle().fill(.white).padding(2).shadow(color: .black.opacity(0.25), radius: 1, y: 0.5) }
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 9).fill(.white.opacity(hovering || focused ? 0.1 : 0)))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.lamp.opacity(focused ? 0.6 : 0), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Night Mode")
        .accessibilityHint("Quiet talk comes up and loud moments come down")
        .accessibilityAddTraits([.isToggle, .isButton])
        .accessibilityValue(on ? "On" : "Off")
        .accessibilityAction { action() }
    }
}
