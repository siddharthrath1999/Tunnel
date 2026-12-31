// The player's subtitle superpowers: adding a subtitle file, lining it up with the
// film's speech, and making subtitles in the viewer's language on this Mac. Each shows
// its progress in the Audio and Subtitles panel, can be stopped, and says how it went.
import AppKit
import Translation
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
        let fitting = files.filter { $0.language.flatMap(languageCode) == habit }
        return fitting.first { !$0.isPictures } ?? fitting.first // text is sharp at any size
    }

    var selectedSubtitleFile: SubtitleFile? {
        subtitleFiles.first { $0.id == selectedSubtitle }
    }

    /// File > Add Subtitle File… (or the panel's button): picks a file and shows it.
    func chooseSubtitleFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = SubtitleFiles.extensions.compactMap { UTType(filenameExtension: $0) }
        if url.isFileURL { panel.directoryURL = url.deletingLastPathComponent() }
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
        let added = SubtitleFiles.languages(in: file, named: String(stem.drop { $0 != "." })).map {
            SubtitleFile(id: id + $0.stream, url: file, language: $0.language, origin: .added, stream: $0.stream)
        }
        subtitleFiles += added
        // A DVD's file may hold several languages: the viewer's usual one, or their own, if it's there.
        let wanted = [ViewerMemory.subtitleLanguage, PlayerModel.viewerLanguage].compactMap { $0 }
        let best = wanted.lazy.compactMap { language in added.first { $0.language.flatMap(PlayerModel.languageCode) == language } }.first
        selectSubtitle((best ?? added[0]).id)
    }

    /// Those that weren't here yet when the film opened join the list.
    func findLateSubtitles() {
        let known = Set(subtitleFiles.map { "\($0.stream) \($0.url.standardizedFileURL.path)" })
        let next = (subtitleFiles.map(\.id).max() ?? SubtitleFiles.firstID - 1) + 1
        let late = SubtitleFiles.find(for: url).filter { !known.contains("\($0.stream) \($0.url.standardizedFileURL.path)") }.enumerated().map {
            SubtitleFile(id: next + Int32($0.offset), url: $0.element.url, language: $0.element.language, origin: $0.element.origin, from: $0.element.from, stream: $0.element.stream)
        }
        subtitleFiles += late
        subtitleTracks += late.map { Track(id: $0.id, name: $0.name, detail: $0.detail) }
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
            let timing = timing(of: file)
            if selectedSubtitle == file.id { session.setSubtitleTiming(scale: timing.scale, offset: timing.offset); tv.choiceMayHaveChanged() }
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

    /// "Make Subtitles in English": in the viewer's own language.
    var makeSubtitlesTitle: String { "Make Subtitles in \(PlayerModel.languageName(PlayerModel.viewerLanguage))" }

    /// Whether Make Subtitles has anything to work from: sound to listen to, or subtitles to translate.
    var canMakeSubtitles: Bool { !audioTracks.isEmpty || !subtitleTracks.isEmpty }

    /// Make Subtitles in the viewer's language (decision D35). When the film has subtitles
    /// written by people in another language, Tunnel translates them; otherwise it listens to
    /// the film, and translates what it heard when that's another language. Then it shows them.
    func makeSubtitles() {
        guard subtitleTask == nil, canMakeSubtitles else { return }
        let target = PlayerModel.viewerLanguage
        let spoken = session.audio.flatMap { PlayerModel.languageCode(cString($0.language)) }
        let sources = translationSources(into: target, spoken: spoken)
        let film = url, folder = SubtitleFiles.madeFolder(for: url), canListen = !audioTracks.isEmpty
        let cancel = SubtitleCancel()
        subtitleCancel = cancel
        subtitleWork = SubtitleWork(title: "Getting ready…", progress: 0)
        Trace.note("subtitles: making them in \(target) for \(film.lastPathComponent), the sound in \(spoken ?? "a language it doesn't say"); "
            + (sources.isEmpty ? "nothing to translate" : "could translate " + sources.map(\.description).joined(separator: ", ")))
        subtitleTask = Task { [weak self] in
            do {
                guard let made = try await self?.make(in: target, spoken: spoken, sources: sources, film: film, folder: folder,
                                                      canListen: canListen, cancel: cancel) else { return }
                self?.finishMaking(made)
            } catch is CancellationError {
                self?.endWork()
            } catch {
                self?.endWork()
                self?.say("Subtitles couldn’t be made", "\(error)", symbol: "exclamationmark.triangle")
            }
        }
    }

    /// Subtitles written by people that Make Subtitles can translate, or ones it heard before.
    struct SubtitleSource {
        enum Kind: Equatable {
            case stream(Int32)
            case file(URL)
        }
        let kind: Kind
        let language: String
        /// In words, for the message afterwards: "the film’s French subtitles".
        let description: String
    }

    /// What Make Subtitles could translate into `target`, best first: subtitles written by
    /// people (English first, as translations from it are best, then the language spoken, then
    /// any other; files before the film's own, which take a read of the whole film), then
    /// subtitles heard earlier in the language spoken, which saves listening again.
    func translationSources(into target: String, spoken: String?) -> [SubtitleSource] {
        var found: [(source: SubtitleSource, rank: Int)] = []
        func rank(_ language: String, stream: Bool, sdh: Bool) -> Int {
            (language == "en" && target != "en" ? 0 : language == spoken ? 10 : 20) + (stream ? 2 : 0) + (sdh ? 1 : 0)
        }
        for info in session.subtitleTracks where !info.is_forced && PlayerModel.canReadLines(info) {
            guard let language = PlayerModel.languageCode(cString(info.language)), language != target else { continue }
            let source = SubtitleSource(kind: .stream(info.index), language: language,
                                        description: "the film’s \(PlayerModel.languageName(language)) subtitles")
            found.append((source, rank(language, stream: true, sdh: PlayerModel.isSDH(info))))
        }
        for file in subtitleFiles {
            switch file.origin {
            case .beside where file.isPictures, .added where file.isPictures:
                continue // nothing to read
            case .beside, .added:
                let named = file.language.flatMap(PlayerModel.languageCode)
                guard let language = named ?? SubtitleTranslator.language(of: SubtitleTranslator.lines(inFile: file.url)),
                      language != target else { continue }
                let dotted = "." + file.url.deletingPathExtension().lastPathComponent.lowercased() + "."
                let sdh = [".sdh.", ".cc.", ".hi."].contains { dotted.contains($0) }
                let source = SubtitleSource(kind: .file(file.url), language: language,
                                            description: "the \(PlayerModel.languageName(language)) subtitle file")
                found.append((source, rank(language, stream: false, sdh: sdh)))
            case .made:
                guard let language = file.language, language != target, language == spoken ?? language else { continue }
                let source = SubtitleSource(kind: .file(file.url), language: language,
                                            description: "the \(PlayerModel.languageName(language)) subtitles made earlier")
                found.append((source, 1000))
            case .translated:
                continue
            }
        }
        return found.sorted { $0.rank < $1.rank }.map(\.source)
    }

    /// What Make Subtitles made: the file to show, and what it came from.
    struct MadeSubtitles {
        let file: URL
        let language: String
        /// The language it was translated from, if it was.
        let from: String?
        /// What it translated, in words, when that was subtitles rather than what it heard.
        let source: String?
        /// What it heard first, when it listened and then translated.
        let heard: URL?
    }

    private func make(in target: String, spoken: String?, sources: [SubtitleSource], film: URL, folder: URL,
                      canListen: Bool, cancel: SubtitleCancel) async throws -> MadeSubtitles {
        // Subtitles written by people, in another language: translate them.
        for source in sources {
            switch await SubtitleTranslator.readiness(from: source.language, to: target) {
            case .unsupported: continue
            case .needsLanguages: try await getLanguages(source.language, target)
            case .ready: break
            }
            guard let cues = try await readLines(source, film: film, cancel: cancel), cues.count >= 3 else { continue }
            let file = try await translate(cues, from: source.language, to: target, into: folder, cancel: cancel)
            return MadeSubtitles(file: file, language: target, from: source.language, source: source.description, heard: nil)
        }
        // None: listen to the film, in the language it says it speaks (or the viewer's),
        // then translate what it heard if that's another language.
        guard canListen else {
            guard let first = sources.first else { throw SubtitleTranslator.Problem.nothing }
            throw SubtitleTranslator.Problem.languages(PlayerModel.languageName(first.language), PlayerModel.languageName(target))
        }
        let heard = spoken ?? target
        guard await SubtitleMaker.listener(for: Locale(identifier: heard)) != nil else {
            throw SubtitleMaker.Problem.language(PlayerModel.languageName(heard))
        }
        if heard != target {
            switch await SubtitleTranslator.readiness(from: heard, to: target) {
            case .unsupported: throw SubtitleTranslator.Problem.languages(PlayerModel.languageName(heard), PlayerModel.languageName(target))
            case .needsLanguages: try await getLanguages(heard, target)
            case .ready: break
            }
        }
        let heardFile = try await SubtitleMaker.make(for: film, stream: session.audio?.index, into: folder, locale: Locale(identifier: heard)) { [weak self] title, progress in
            DispatchQueue.main.async {
                if self?.subtitleCancel === cancel { self?.subtitleWork = SubtitleWork(title: title, progress: progress) }
            }
        }
        guard heard != target else { return MadeSubtitles(file: heardFile, language: target, from: nil, source: nil, heard: nil) }
        let file = try await translate(SubtitleTranslator.lines(inFile: heardFile), from: heard, to: target, into: folder, cancel: cancel)
        return MadeSubtitles(file: file, language: target, from: heard, source: nil, heard: heardFile)
    }

    /// A source's lines: a file's straight away, the film's own after reading the whole film.
    private func readLines(_ source: SubtitleSource, film: URL, cancel: SubtitleCancel) async throws -> [Cue]? {
        switch source.kind {
        case .file(let file):
            return SubtitleTranslator.lines(inFile: file)
        case .stream(let index):
            subtitleWork = SubtitleWork(title: "Reading the film’s subtitles…", progress: 0)
            let outcome: Result<[Cue]?, Error> = await withCheckedContinuation { done in
                SubtitleSync.queue.async { [weak self] in
                    do {
                        let cues = try SubtitleTranslator.lines(inStream: index, of: film, isCancelled: { cancel.isCancelled }) { progress in
                            DispatchQueue.main.async {
                                if self?.subtitleCancel === cancel { self?.subtitleWork?.progress = progress }
                            }
                        }
                        done.resume(returning: .success(cues))
                    } catch {
                        done.resume(returning: .failure(error))
                    }
                }
            }
            guard let cues = try outcome.get() else { throw CancellationError() }
            Trace.note("subtitles: read \(cues.count) lines from the film’s stream \(index)")
            return cues
        }
    }

    /// Translates the lines and keeps them for the film, named for both languages.
    private func translate(_ cues: [Cue], from source: String, to target: String, into folder: URL, cancel: SubtitleCancel) async throws -> URL {
        subtitleWork = SubtitleWork(title: "Translating into \(PlayerModel.languageName(target))…", progress: 0)
        let started = Date()
        let translated = try await SubtitleTranslator.translate(cues, from: source, to: target) { [weak self] progress in
            DispatchQueue.main.async {
                if self?.subtitleCancel === cancel { self?.subtitleWork?.progress = progress }
            }
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent(SubtitleFiles.madeName(language: target, from: source))
        try translated.srt.write(to: file, atomically: true, encoding: .utf8)
        Trace.note(String(format: "subtitles: translated %d lines from %@ into %@ in %.1f s", cues.count, source, target, Date().timeIntervalSince(started)))
        return file
    }

    /// Asks macOS for two languages to translate with; macOS asks the viewer first, then
    /// downloads them from Apple once. The player window's translation task does the asking.
    private func getLanguages(_ source: String, _ target: String) async throws {
        let names = (PlayerModel.languageName(source), PlayerModel.languageName(target))
        subtitleWork = SubtitleWork(title: "Getting \(names.0) and \(names.1) from Apple…", progress: 0)
        Trace.note("subtitles: asking macOS for \(source) and \(target) to translate")
        let configuration = TranslationSession.Configuration(source: Locale.Language(identifier: source), target: Locale.Language(identifier: target))
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
                languagesWanted = done
                languageRequest = configuration
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.languagesGot(CancellationError()) }
        }
        // macOS answers as soon as the viewer says yes; the download carries on after that.
        subtitleWork = SubtitleWork(title: "Downloading \(names.0) and \(names.1) from Apple…", progress: 0)
        let asked = Date()
        while await SubtitleTranslator.readiness(from: source, to: target) != .ready {
            guard Date().timeIntervalSince(asked) < 600 else { throw SubtitleTranslator.Problem.notGot(names.0, names.1) }
            try await Task.sleep(for: .seconds(2))
        }
        Trace.note(String(format: "subtitles: %@ and %@ on this Mac after %.0f s", source, target, Date().timeIntervalSince(asked)))
    }

    /// The window's translation task has asked macOS for the languages: got them, or not.
    func languagesGot(_ error: Error?) {
        guard let done = languagesWanted else { return }
        languagesWanted = nil
        languageRequest = nil
        if let error { done.resume(throwing: error) } else { done.resume() }
    }

    private func finishMaking(_ made: MadeSubtitles) {
        endWork()
        Trace.note("subtitles: made \(made.file.path)")
        if let heard = made.heard { _ = listMade(heard) }
        let id = listMade(made.file)
        if selectedSubtitle == id { reloadSubtitles(id) } else { selectSubtitle(id) } // the new text
        let language = PlayerModel.languageName(made.language)
        switch (made.from, made.source) {
        case (_?, let source?):
            say("\(language) subtitles, translated on this Mac", "From \(source). They’re kept for this film, under Subtitles.", symbol: "captions.bubble")
        case (let from?, nil):
            say("\(language) subtitles made on this Mac",
                "Tunnel listened to the \(PlayerModel.languageName(from)) and translated it. Both are kept for this film, under Subtitles.",
                symbol: "captions.bubble")
        default:
            say("\(language) subtitles made on this Mac", "They’re kept for this film, under Subtitles.", symbol: "captions.bubble")
        }
    }

    /// A file Make Subtitles saved, in the list (once): its id.
    private func listMade(_ file: URL) -> Int32 {
        if let known = subtitleFiles.first(where: { $0.url.standardizedFileURL == file.standardizedFileURL }) { return known.id }
        let id = (subtitleFiles.map(\.id).max() ?? SubtitleFiles.firstID - 1) + 1
        let kind = SubtitleFiles.madeKind(file.lastPathComponent)
        subtitleFiles.append(SubtitleFile(id: id, url: file, language: kind.language, origin: kind.from == nil ? .made : .translated, from: kind.from))
        return id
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
