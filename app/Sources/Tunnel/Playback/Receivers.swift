// Feeding Apple's renderers on macOS 27 (prototype 5). macOS 27 deprecates
// the callback-style enqueue API; instead the synchronizer hands out a
// "receiver" per renderer, and a Swift task awaits each enqueue until the
// renderer wants more. The receivers are Swift-only, so this part of the app
// must be Swift; the Rust engine keeps reading and preparing packets.
import AVFoundation
import CoreMedia

/// What the session has for a receiver's task.
enum NextSample {
    case sample(CMSampleBuffer)
    /// Nothing right now (the other stream is ahead); ask again shortly.
    case notYet
    /// End of file, or a seek has started a new run.
    case finished
}

@available(macOS 27, *)
final class Receivers {
    private let video: AVSampleBufferVideoRenderer.Receiver?
    private let audio: AVSampleBufferAudioRenderer.Receiver?
    private var feeders: (video: Task<Void, Never>?, audio: Task<Void, Never>?)
    /// Those a flush has called off. One may still hold a sample and hand it over right after the
    /// flush, and Apple's renderer then passes over the new ones that come before it: a jump or a
    /// step would show a wrong picture. So new feeders wait for them to end, and flush once more.
    private var calledOff: (video: Task<Void, Never>?, audio: Task<Void, Never>?)
    private var watchers: [Task<Void, Never>] = []
    private weak var session: Session?
    private let lock = NSLock()
    private var state = (video: "waiting", audio: "waiting")
    private var problems: [String] = []

    init(synchronizer: AVSampleBufferRenderSynchronizer,
         video videoRenderer: AVSampleBufferVideoRenderer?,
         audio audioRenderer: AVSampleBufferAudioRenderer?) {
        video = videoRenderer.map { synchronizer.sampleBufferReceiver(adding: $0) }
        audio = audioRenderer.map { synchronizer.sampleBufferReceiver(adding: $0) }
        watchEvents()
    }

    deinit {
        feeders.video?.cancel()
        feeders.audio?.cancel()
        watchers.forEach { $0.cancel() }
    }

    /// Starts one task per receiver for the session's current run.
    func start(session: Session, run: Int, videoRun: Int) {
        lock.lock()
        defer { lock.unlock() }
        self.session = session
        callOff()
        feeders = (video.map { feed($0, session: session, run: videoRun, after: calledOff.video) },
                   audio.map { feed($0, session: session, run: run, after: calledOff.audio) })
    }

    /// Drops the pictures enqueued, moves the (paused) clock to `time` and starts on them again;
    /// the sound isn't touched.
    func restartVideo(session: Session, run: Int, at time: CMTime) {
        guard let video else { return }
        lock.lock()
        defer { lock.unlock() }
        callOff(audio: false)
        video.flush()
        feeders.video = feed(video, session: session, run: run, after: calledOff.video, at: time)
    }

    /// Drops the sound enqueued and goes on with what the session has now; the pictures aren't touched.
    func restartSound(session: Session, run: Int) {
        guard let audio else { return }
        lock.lock()
        defer { lock.unlock() }
        callOff(video: false)
        audio.flush()
        feeders.audio = feed(audio, session: session, run: run, after: calledOff.audio)
    }

    /// (With `lock` held.)
    private func callOff(video: Bool = true, audio: Bool = true) {
        if video, let feeder = feeders.video { feeder.cancel(); calledOff.video = feeder; feeders.video = nil }
        if audio, let feeder = feeders.audio { feeder.cancel(); calledOff.audio = feeder; feeders.audio = nil }
    }

    func loseFeederForTest(video isVideo: Bool) {
        lock.lock()
        defer { lock.unlock() }
        toLose = isVideo
    }
    private var toLose: Bool?
    /// Never comes back from macOS, if the self-test wants it so.
    private func isLost(video isVideo: Bool) async -> Bool {
        let mine = lock.withLock { () -> Bool in
            defer { if toLose == isVideo { toLose = nil } }
            return toLose == isVideo
        }
        if mine { try? await Task.sleep(for: .seconds(60)) }
        return mine
    }

    /// Drops everything enqueued, for a seek; the session then starts a new run.
    func flush() {
        lock.lock()
        callOff()
        lock.unlock()
        video?.flush()
        audio?.flush()
    }

    /// "rendering", "waiting" or "FAILED" for each renderer, and any problems.
    var report: (video: String, audio: String, problems: [String]) {
        lock.lock()
        defer { lock.unlock() }
        return (state.video, state.audio, problems)
    }

    private func set(video isVideo: Bool, _ value: String, problem: String? = nil) {
        lock.lock()
        if isVideo { state.video = value } else { state.audio = value }
        if let problem, problems.count < 20 { problems.append(problem) }
        lock.unlock()
        if let problem { log((isVideo ? "video: " : "audio: ") + problem) }
    }

    private func feed(_ receiver: AVSampleBufferVideoRenderer.Receiver, session: Session, run: Int, after old: Task<Void, Never>?,
                      at time: CMTime? = nil) -> Task<Void, Never> {
        Task.detached { [weak self, weak session] in
            if let old {
                await old.value
                if Task.isCancelled { return }
                // (The plain flush isn't always over when it returns: it could take the first
                // picture handed over after it with it.)
                await receiver.flush(removingDisplayedImage: false)
            }
            if let time, await session?.stepClock(to: time, run: run) != true { return }
            while !Task.isCancelled {
                guard let session else { return }
                switch await session.nextSample(video: true, run: run) {
                case .finished: return
                case .notYet: try? await Task.sleep(for: .milliseconds(5))
                case .sample(let sample):
                    if await self?.isLost(video: true) == true { return }
                    do {
                        switch try await receiver.enqueue(CMReadySampleBuffer(unsafeBuffer: sample)) {
                        case .enqueued:
                            self?.set(video: true, "rendering")
                            session.counted(video: true, run: run)
                        case .enqueuedWithDecodeFailures(let errors):
                            self?.set(video: true, "rendering", problem: "decode failures: \(errors)")
                            session.pictureFailed()
                        case .cancelledDueToFlush:
                            return
                        case .cancelledDueToFlushRequiredToResume(let error):
                            self?.set(video: true, "waiting", problem: "needs a flush to resume: \(error)")
                            session.restartHere()
                            return
                        case .cancelledDueToError(let error):
                            self?.set(video: true, "FAILED", problem: "\(error)")
                            session.pictureFailed()
                            return
                        @unknown default:
                            self?.set(video: true, "rendering", problem: "unknown enqueue result")
                        }
                    } catch {
                        return // the task was cancelled
                    }
                }
            }
        }
    }

    private func feed(_ receiver: AVSampleBufferAudioRenderer.Receiver, session: Session, run: Int, after old: Task<Void, Never>?) -> Task<Void, Never> {
        Task.detached { [weak self, weak session] in
            if let old {
                await old.value
                if Task.isCancelled { return }
                receiver.flush()
            }
            while !Task.isCancelled {
                guard let session else { return }
                switch await session.nextSample(video: false, run: run) {
                case .finished: return
                case .notYet: try? await Task.sleep(for: .milliseconds(5))
                case .sample(let sample):
                    if await self?.isLost(video: false) == true { return }
                    do {
                        switch try await receiver.enqueue(CMReadySampleBuffer(unsafeBuffer: sample)) {
                        case .enqueued:
                            self?.set(video: false, "rendering")
                            session.counted(video: false, run: run)
                        case .enqueuedWithSuggestedFlush(let reasons):
                            // Other speakers, say. (It has taken this piece too, and goes on taking them.)
                            self?.set(video: false, "rendering", problem: "Apple suggests a flush: \(reasons)")
                            session.counted(video: false, run: run)
                            session.refillSound(run: run, isGone: reasons.contains { if case .wasFlushedAutomatically = $0 { true } else { false } })
                        case .cancelledDueToFlush:
                            return
                        case .cancelledDueToError(let error):
                            self?.set(video: false, "FAILED", problem: "\(error)")
                            return
                        @unknown default:
                            self?.set(video: false, "rendering", problem: "unknown enqueue result")
                        }
                    } catch {
                        return
                    }
                }
            }
        }
    }

    private func askForSound(isGone: Bool) { lock.withLock { session }?.refillSound(isGone: isGone) }

    /// Logs what the renderers report on their own (decode failures, an
    /// output change), replacing the old notifications.
    private func watchEvents() {
        if let video {
            watchers.append(Task.detached { [weak self] in
                for await event in video.renderingEventsAfterFinishedEnqueuing {
                    switch event {
                    case .didFailToDecode(let errors): self?.set(video: true, "rendering", problem: "failed to decode: \(errors)")
                    case .requiresFlushToResumeDecoding(let error): self?.set(video: true, "waiting", problem: "requires a flush: \(error)")
                    case .failed(let error): self?.set(video: true, "FAILED", problem: "\(error)")
                    @unknown default: self?.set(video: true, "rendering", problem: "unknown event")
                    }
                }
            })
        }
        if let audio {
            watchers.append(Task.detached { [weak self] in
                for await event in audio.renderingEventsAfterFinishedEnqueuing {
                    switch event {
                    case .wasFlushedAutomatically(let time):
                        self?.set(video: false, "rendering", problem: "flushed automatically at \(time.seconds) s")
                        self?.askForSound(isGone: true)
                    case .outputConfigurationChanged:
                        self?.set(video: false, "rendering", problem: "output changed")
                        self?.askForSound(isGone: false)
                    case .failed(let error): self?.set(video: false, "FAILED", problem: "\(error)")
                    @unknown default: self?.set(video: false, "rendering", problem: "unknown event")
                    }
                }
            })
        }
    }
}
