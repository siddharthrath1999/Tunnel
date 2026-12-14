// The player's subtitle superpowers: adding a subtitle file, lining it up with the
// film's speech, and making subtitles on this Mac. Each shows its progress in the
// Audio and Subtitles panel, can be stopped, and says how it went.
import AppKit
import UniformTypeIdentifiers

/// What Tunnel is doing with subtitles, for the panel.
struct SubtitleWork: Equatable {
    var title: String
    var progress: Double
}

/// A stop button the background work checks.
final class SubtitleCancel: @unchecked Sendable {
    private let lock = NSLock()
    private var stopped = false
    var isCancelled: Bool { lock.withLock { stopped } }
    func cancel() { lock.withLock { stopped = true } }
}

extension PlayerModel {
    /// The subtitle file that fits the viewer's habit: their usual subtitle language.
    static func preferredFile(_ files: [SubtitleFile]) -> SubtitleFile? {
        guard let habit = ViewerMemory.subtitleLanguage, habit != "off" else { return nil }
        return files.first { $0.language.flatMap(languageCode) == habit }
    }

    var selectedSubtitleFile: SubtitleFile? {
        subtitleFiles.first { $0.id == selectedSubtitle }
    }

    /// File > Add Subtitle File… (or the panel's button): picks a file and shows it.
    func chooseSubtitleFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = SubtitleFiles.extensions.compactMap { UTType(filenameExtension: $0) }
        panel.directoryURL = url.deletingLastPathComponent()
        panel.message = "Choose subtitles for “\(title)”"
        panel.prompt = "Add"
        if panel.runModal() == .OK, let file = panel.url { addSubtitleFile(file) }
    }

    /// Shows a subtitle file the viewer has, and keeps it in the list for this film.
    func addSubtitleFile(_ file: URL) {
        if let known = subtitleFiles.first(where: { $0.url.standardizedFileURL == file.standardizedFileURL }) {
            return selectSubtitle(known.id)
        }
        let id = (subtitleFiles.map(\.id).max() ?? SubtitleFiles.firstID - 1) + 1
        let stem = file.deletingPathExtension().lastPathComponent
        let language = SubtitleFiles.language(in: String(stem.drop { $0 != "." }))
        subtitleFiles.append(SubtitleFile(id: id, url: file, language: language, origin: .added))
        selectSubtitle(id)
    }

    /// Lines the showing subtitle file up with the speech, and remembers how.
    func syncSubtitles() {
        guard subtitleTask == nil, let file = selectedSubtitleFile else { return }
        let film = url, cues = session.subtitleCueTimes(), kept = SubtitleSync.keptFile(for: film)
        guard cues.count >= 3 else {
            return say("These subtitles have too few lines to line up", "Try another file.", symbol: "captions.bubble")
        }
        let cancel = SubtitleCancel()
        subtitleCancel = cancel
        subtitleWork = SubtitleWork(title: "Lining up with the speech…", progress: 0)
        Trace.note("subtitles: lining up \(file.url.lastPathComponent)")
        subtitleTask = Task { [weak self] in
            let outcome: Result<SubtitleSync.Fit?, Error> = await withCheckedContinuation { done in
                SubtitleSync.queue.async {
                    do {
                        let speech = try SubtitleSync.speech(for: film, kept: kept, isCancelled: { cancel.isCancelled }) { progress in
                            DispatchQueue.main.async { self?.subtitleWork?.progress = progress }
                        }
                        done.resume(returning: .success(speech.map { SubtitleSync.fit(cues, to: $0) }))
                    } catch {
                        done.resume(returning: .failure(error))
                    }
                }
            }
            self?.finishSync(outcome, file: file)
        }
    }

    private func finishSync(_ outcome: Result<SubtitleSync.Fit?, Error>, file: SubtitleFile) {
        subtitleTask = nil
        subtitleCancel = nil
        subtitleWork = nil
        switch outcome {
        case .success(nil):
            return // stopped
        case .success(let fit?) where fit.found:
            Trace.note(String(format: "subtitles: lined up, scale %.5f, offset %.3f s, score %.3f (next best %.3f)",
                              fit.scale, fit.offset, fit.score, fit.runnerUp))
            ViewerMemory.rememberSubtitleTiming((fit.scale, fit.offset), for: file.url)
            if selectedSubtitle == file.id { session.setSubtitleTiming(scale: fit.scale, offset: fit.offset) }
            lastSync = fit
            say("Subtitles lined up with the speech", SubtitleSync.describe(fit) + ".", symbol: "waveform")
        case .success(let fit?):
            Trace.note(String(format: "subtitles: no clear fit, score %.3f (next best %.3f)", fit.score, fit.runnerUp))
            lastSync = fit
            say("These subtitles don’t seem to match", "Tunnel couldn’t find where they fit this film’s speech. Try another file.",
                symbol: "captions.bubble")
        case .failure(let error):
            say("Tunnel couldn’t listen to this film", "\(error)", symbol: "exclamationmark.triangle")
        }
    }

    /// Writes subtitles for the film on this Mac, then shows them.
    func makeSubtitles() {
        guard subtitleTask == nil, !audioTracks.isEmpty else { return }
        let film = url, folder = SubtitleFiles.madeFolder(for: url)
        let locale = SubtitleMaker.locale(forAudioLanguage: session.audio.flatMap { PlayerModel.languageCode(cString($0.language)) })
        subtitleWork = SubtitleWork(title: "Getting ready…", progress: 0)
        Trace.note("subtitles: making them for \(film.lastPathComponent) in \(locale.identifier)")
        subtitleTask = Task { [weak self] in
            do {
                let file = try await SubtitleMaker.make(for: film, into: folder, locale: locale) { title, progress in
                    DispatchQueue.main.async { self?.subtitleWork = SubtitleWork(title: title, progress: progress) }
                }
                self?.finishMaking(file)
            } catch is CancellationError {
                self?.endWork()
            } catch {
                self?.endWork()
                self?.say("Subtitles couldn’t be made", "\(error)", symbol: "exclamationmark.triangle")
            }
        }
    }

    private func finishMaking(_ file: URL) {
        endWork()
        Trace.note("subtitles: made \(file.path)")
        if let known = subtitleFiles.first(where: { $0.url.standardizedFileURL == file.standardizedFileURL }) {
            if selectedSubtitle == known.id { reloadSubtitles(known.id) } else { selectSubtitle(known.id) } // the new text
        } else {
            let id = (subtitleFiles.map(\.id).max() ?? SubtitleFiles.firstID - 1) + 1
            subtitleFiles.append(SubtitleFile(id: id, url: file, language: String(file.deletingPathExtension().lastPathComponent), origin: .made))
            selectSubtitle(id)
        }
        say("Subtitles made on this Mac", "They’re kept for this film, under Subtitles.", symbol: "captions.bubble")
    }

    func cancelSubtitleWork() {
        subtitleCancel?.cancel()
        subtitleTask?.cancel()
        endWork()
    }

    private func endWork() {
        subtitleTask = nil
        subtitleCancel = nil
        subtitleWork = nil
    }

    private func say(_ title: String, _ message: String, symbol: String) {
        post(PlaybackNotice(title: title, message: message, detail: nil, symbol: symbol, clearsItself: true, lasts: 5))
    }
}
