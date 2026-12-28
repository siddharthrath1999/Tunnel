// The film in the front window, in Control Center's Now Playing. The keyboard's
// media keys and the buttons on headphones and speakers control it.
import AppKit
import MediaPlayer

@MainActor
final class NowPlaying {
    static let shared = NowPlaying()
    private weak var model: PlayerModel?
    private var commandsReady = false

    /// `model`'s film becomes the one Now Playing shows and the media keys control.
    func show(_ model: PlayerModel) {
        self.model = model
        prepareCommands()
        update(model)
    }

    func update(_ model: PlayerModel) {
        guard model === self.model else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: model.title,
            MPMediaItemPropertyPlaybackDuration: model.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: model.seekTarget ?? model.time,
            MPNowPlayingInfoPropertyPlaybackRate: model.isPlaying ? model.speed : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.video.rawValue,
        ]
        if let detail = model.detail { info[MPMediaItemPropertyArtist] = detail }
        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = info
        center.playbackState = model.isPlaying ? .playing : .paused
    }

    func clear(_ model: PlayerModel) {
        guard model === self.model else { return }
        self.model = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        MPNowPlayingInfoCenter.default().playbackState = .stopped
    }

    /// The skip length chosen in Settings, for the media keys and Control Center's buttons.
    func updateSkipIntervals() {
        let commands = MPRemoteCommandCenter.shared()
        commands.skipForwardCommand.preferredIntervals = [NSNumber(value: Preferences.shared.skipSeconds)]
        commands.skipBackwardCommand.preferredIntervals = [NSNumber(value: Preferences.shared.skipSeconds)]
    }

    /// For tests: what a media key would do, without pressing one.
    func press(_ command: String) {
        guard let model else { return }
        switch command {
        case "playPause": model.togglePlay()
        case "forward": model.skip(model.skipSeconds)
        case "back": model.skip(-model.skipSeconds)
        default: break
        }
    }

    private func prepareCommands() {
        guard !commandsReady, !SelfTest.inCorner else { return } // (a check beside somebody at work leaves them their keys)
        commandsReady = true
        let commands = MPRemoteCommandCenter.shared()
        func on(_ command: MPRemoteCommand, _ action: @escaping @MainActor (PlayerModel, MPRemoteCommandEvent) -> Void) {
            command.isEnabled = true
            command.addTarget { [weak self] event in
                MainActor.assumeIsolated {
                    guard let model = self?.model else { return .noActionableNowPlayingItem }
                    action(model, event)
                    return .success
                }
            }
        }
        on(commands.togglePlayPauseCommand) { model, _ in model.togglePlay(from: "a media key") }
        on(commands.playCommand) { model, _ in if !model.isPlaying { model.togglePlay(from: "a media key") } }
        on(commands.pauseCommand) { model, _ in if model.isPlaying { model.togglePlay(from: "a media key") } }
        commands.skipForwardCommand.preferredIntervals = [NSNumber(value: Preferences.shared.skipSeconds)]
        commands.skipBackwardCommand.preferredIntervals = [NSNumber(value: Preferences.shared.skipSeconds)]
        on(commands.skipForwardCommand) { model, _ in model.skip(model.skipSeconds) }
        on(commands.skipBackwardCommand) { model, _ in model.skip(-model.skipSeconds) }
        // The keyboard's ⏮ and ⏭ keys: a skip for now; the next episode once Up Next exists.
        on(commands.nextTrackCommand) { model, _ in model.skip(model.skipSeconds) }
        on(commands.previousTrackCommand) { model, _ in model.skip(-model.skipSeconds) }
        commands.changePlaybackRateCommand.supportedPlaybackRates = PlayerModel.speeds.map { NSNumber(value: $0) }
        on(commands.changePlaybackRateCommand) { model, event in
            guard let rate = (event as? MPChangePlaybackRateCommandEvent)?.playbackRate, rate > 0 else { return }
            model.setSpeed(PlayerModel.speeds.min { abs($0 - Double(rate)) < abs($1 - Double(rate)) } ?? 1)
        }
        on(commands.changePlaybackPositionCommand) { model, event in
            if let event = event as? MPChangePlaybackPositionCommandEvent { model.seek(to: event.positionTime) }
        }
    }
}
