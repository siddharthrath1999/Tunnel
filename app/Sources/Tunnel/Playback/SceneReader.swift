// A film's finished pictures in order, from any place in it, for whatever isn't playing it: previews
// (PreviewMaker) and the TV recordings' test. A film that plays has `Session`.
import CoreMedia
import CoreVideo
import CTunnel

/// Not thread-safe: it belongs to the queue of whoever made it.
final class SceneReader {
    private(set) var info: TNStreamInfo
    private let demuxer: OpaquePointer
    private var format: CMVideoFormatDescription?
    private let engine: PictureDecoder?
    private let apple: AppleDecoder?
    private let decoder: FrameSource
    let whole: WholePictures?
    /// How much of the film it has read, sound and all.
    private(set) var bytes = 0
    /// A part of the file couldn't be read (one in the cloud that isn't on this Mac, say). The engine keeps to that:
    /// for what comes after it, the film has to be opened again.
    private(set) var isBroken = false

    /// What's in the film, for the library. (Before any picture is read: it moves the place in the film.)
    var contents: Library.Contents { Library.contents(of: demuxer) }
    /// Dolby Vision 5 has no standard picture underneath: it would come out in the wrong colours.
    var hasStandardPicture: Bool { !(info.has_dolby_vision && info.dv_bl_signal_compatibility_id == 0) }

    /// `raw`: a TV recording's pictures just as they were stored, not made whole.
    init?(_ path: String, raw: Bool = false) {
        var handle: OpaquePointer?
        guard tn_demuxer_open(path, &handle) == 0, let handle else { return nil }
        let video = (0..<tn_demuxer_stream_count(handle)).lazy.compactMap { index -> TNStreamInfo? in
            var info = TNStreamInfo()
            return tn_demuxer_stream_info(handle, index, &info) == 0 && info.kind == 1 ? info : nil
        }.first
        guard let info = video else { tn_demuxer_close(handle); return nil }
        let format = try? makeVideoFormat(info, dolbyVision: .off)
        let engine = format == nil ? try? PictureDecoder(handle, info) : nil, apple = format == nil ? nil : AppleDecoder(info)
        guard let decoder: any FrameSource = engine ?? apple else { tn_demuxer_close(handle); return nil }
        demuxer = handle
        (self.info, self.format, self.engine, self.apple) = (info, format, engine, apple)
        whole = raw ? nil : WholePictures(decoder)
        self.decoder = whole ?? decoder
    }

    deinit { tn_demuxer_close(demuxer) }

    /// Goes to the full picture at a time, or the last one before it.
    func jump(to seconds: Double) -> Bool {
        decoder.flush()
        guard tn_demuxer_seek(demuxer, max(0, seconds)) >= 0 else { isBroken = true; return false }
        return true
    }

    /// The next picture, passing over those that end before `from`. Nil at the film's end, or where the
    /// picture changes its size partway.
    func next(from: CMTime? = nil) -> DecodedFrame? {
        while true {
            switch decoder.next(after: from, until: .infinity) {
            case .frame(let frame): return frame
            case .later: continue
            case .wantsPackets: if decoder.isOver { return nil }
            }
            var packet = TNPacket()
            let read = tn_demuxer_read(demuxer, &packet)
            guard read == 0 else { if read < 0 { isBroken = true }; decoder.finish(); continue }
            bytes += Int(packet.size)
            guard packet.stream_index == info.index else { continue }
            if packet.new_setup {
                var now = TNStreamInfo()
                guard tn_demuxer_stream_info(demuxer, info.index, &now) == 0, (now.width, now.height) == (info.width, info.height) else { return nil }
                info = now
                if format != nil { format = try? makeVideoFormat(now, dolbyVision: .off) }
            }
            if let engine { engine.send(from: demuxer); continue }
            guard let format, let bytes = packet.data, let block = makeBlockBuffer(bytes, Int(packet.size)) else { continue }
            var timing = CMSampleTimingInfo(duration: streamTime(packet.duration, info), presentationTimeStamp: streamTime(packet.pts, info),
                                            decodeTimeStamp: streamTime(packet.dts, info))
            var size = Int(packet.size), sample: CMSampleBuffer?
            CMSampleBufferCreateReady(allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: 1, sampleTimingEntryCount: 1,
                                      sampleTimingArray: &timing, sampleSizeEntryCount: 1, sampleSizeArray: &size, sampleBufferOut: &sample)
            guard let sample else { continue }
            if !packet.keyframe { // (makeVideoSample says so too: the decoder starts afresh at a full picture)
                let notes = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true) as? [NSMutableDictionary]
                notes?.first?[kCMSampleAttachmentKey_NotSync] = true
            }
            apple?.send(sample, fields: packet.fields)
        }
    }
}
