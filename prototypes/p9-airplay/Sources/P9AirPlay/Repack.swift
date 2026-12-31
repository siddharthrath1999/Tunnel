// Turns a piece of a film into a stream a TV can fetch (HTTP Live Streaming, in fragments of MP4): the picture and the sound
// as they are where Apple's formats allow it, converted where they don't. For the trial that's the Mac's own ffmpeg, as a
// program of its own; Tunnel itself would do it with the libraries it has.
import Foundation

struct Stream: Decodable {
    struct Side: Decodable { let side_data_type: String; let dv_profile, dv_level, dv_bl_signal_compatibility_id: Int? }
    let index: Int, codec_type: String, codec_name: String?, profile: String?, pix_fmt: String?, level, width, height, channels: Int?
    let field_order, color_transfer, r_frame_rate, sample_rate: String?, side_data_list: [Side]?
    var dolbyVision: Side? { side_data_list?.first { $0.side_data_type.hasPrefix("DOVI") } }
}

struct Plan {
    var picture = "", sound = "", words = "" // what happens to each, for the table
    var copiesPicture = false, copiesSound = false
    var codecs: [String] = [], supplemental: String?, range = "SDR"
    var arguments: [String] = []
    var subtitles: Int? // a text track's place among the subtitles
    var video: Stream?
}

enum Repack {
    static let ffmpeg = "/opt/homebrew/bin/ffmpeg", ffprobe = "/opt/homebrew/bin/ffprobe"

    @discardableResult static func run(_ program: String, _ arguments: [String]) throws -> (output: Data, status: Int32, errors: String) {
        let process = Process(), out = Pipe(), errors = Pipe()
        process.executableURL = URL(fileURLWithPath: program)
        process.arguments = arguments
        (process.standardOutput, process.standardError, process.standardInput) = (out, errors, FileHandle.nullDevice)
        var said = Data()
        let reader = DispatchQueue(label: "errors")
        try process.run()
        reader.async { said = errors.fileHandleForReading.readDataToEndOfFile() }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        reader.sync {}
        return (data, process.terminationStatus, String(decoding: said, as: UTF8.self))
    }

    static func streams(of film: String) throws -> [Stream] {
        struct Answer: Decodable { let streams: [Stream] }
        return try JSONDecoder().decode(Answer.self, from: run(ffprobe, ["-v", "error", "-of", "json", "-show_streams", film]).output).streams
    }

    /// Where a stream asked for from `time` really begins: a picture that's left as it is can only be cut at a whole one, and the
    /// subtitles have to begin there too.
    static func beginning(_ film: String, _ plan: Plan, near time: Double) -> Double {
        guard time > 0, plan.copiesPicture, let video = plan.video,
              let answer = try? run(ffprobe, ["-v", "error", "-select_streams", String(video.index), "-read_intervals", "\(time)%+#1", "-show_entries", "packet=pts_time", "-of", "csv=p=0", film]).output else { return time }
        return String(decoding: answer, as: UTF8.self).split(whereSeparator: { ",\n".contains($0) }).first.flatMap { Double($0) } ?? time
    }

    /// `lossless` sends DTS-HD, TrueHD and the like without loss, as Apple Lossless, instead of Dolby Digital Plus 5.1.
    static func plan(_ film: String, lossless: Bool = false) throws -> Plan {
        let streams = try streams(of: film)
        var plan = Plan()
        guard let video = streams.first(where: { $0.codec_type == "video" && $0.codec_name != "mjpeg" }) ?? streams.first(where: { $0.codec_type == "video" }) else { throw CocoaError(.fileReadCorruptFile) }
        plan.video = video
        let height = video.height ?? 0, level = video.level ?? 0
        let interlaced = !["progressive", "unknown", nil].contains(video.field_order)
        switch video.color_transfer { case "smpte2084": plan.range = "PQ"; case "arib-std-b67": plan.range = "HLG"; default: plan.range = "SDR" }
        plan.arguments = ["-map", "0:\(video.index)"]
        let main10 = video.pix_fmt == "yuv420p10le", hevcCodec = "hvc1.\(main10 ? 2 : 1).\(main10 ? 4 : 6).L\(max(level, 93)).B0"
        switch (video.codec_name ?? "", video.pix_fmt ?? "") {
        case ("h264", "yuv420p"), ("h264", "yuvj420p"):
            guard !interlaced else { fallthrough }
            plan.copiesPicture = true
            plan.picture = "as it is"
            plan.arguments += ["-c:v", "copy"]
            let profile = ["Constrained Baseline": "42C0", "Baseline": "4200", "Main": "4D40"][video.profile ?? ""] ?? "6400"
            plan.codecs.append("avc1.\(profile)\(String(format: "%02X", level))")
        case ("hevc", "yuv420p"), ("hevc", "yuv420p10le"):
            guard !interlaced else { fallthrough }
            plan.copiesPicture = true
            plan.picture = "as it is"
            plan.arguments += ["-c:v", "copy", "-strict", "unofficial"]
            if let dolby = video.dolbyVision {
                let level = String(format: "%02d", dolby.dv_level ?? 6)
                switch dolby.dv_profile {
                case 5:
                    (plan.picture, plan.range) = ("as it is, Dolby Vision 5", "PQ")
                    plan.arguments += ["-tag:v", "dvh1"]
                    plan.codecs.append("dvh1.05.\(level)")
                case 8:
                    let id = dolby.dv_bl_signal_compatibility_id ?? 1
                    plan.picture = "as it is, Dolby Vision 8.\(id)"
                    plan.arguments += ["-tag:v", "hvc1"]
                    plan.codecs.append(hevcCodec)
                    plan.supplemental = "dvh1.08.\(level)/\(id == 4 ? "db4h" : "db1p")"
                default: // 7: Tunnel's engine makes it 8.1; the trial leaves Dolby's part out
                    (plan.picture, plan.range) = ("as it is, as HDR10 (Tunnel would make it Dolby Vision 8.1)", "PQ")
                    plan.arguments += ["-bsf:v", "dovi_rpu=strip=1", "-tag:v", "hvc1"]
                    plan.codecs.append(hevcCodec)
                }
            } else {
                plan.arguments += ["-tag:v", "hvc1"]
                plan.codecs.append(hevcCodec)
            }
        default:
            let deep = (video.pix_fmt ?? "").contains("10") || (video.pix_fmt ?? "").contains("12") || plan.range != "SDR", big = height > 1088
            plan.picture = "converted to \(deep || big ? "HEVC" : "H.264")\(interlaced ? ", its halves joined" : "")"
            if interlaced { plan.arguments += ["-vf", "bwdif"] }
            if deep || big {
                plan.arguments += ["-c:v", "hevc_videotoolbox", "-tag:v", "hvc1", "-pix_fmt", deep ? "p010le" : "nv12", "-b:v", big ? "35M" : "12M"]
                plan.codecs.append("hvc1.\(deep ? 2 : 1).\(deep ? 4 : 6).L153.B0")
            } else {
                plan.arguments += ["-c:v", "h264_videotoolbox", "-pix_fmt", "yuv420p", "-b:v", height > 720 ? "12M" : "6M"]
                plan.codecs.append("avc1.640029")
            }
            plan.arguments += ["-force_key_frames", "expr:gte(t,n_forced*2)"]
        }
        if let sound = streams.first(where: { $0.codec_type == "audio" }) {
            let channels = sound.channels ?? 2, name = sound.codec_name ?? "?"
            plan.arguments += ["-map", "0:\(sound.index)"]
            switch name {
            case "aac", "ac3", "eac3":
                plan.copiesSound = true
                plan.sound = "as it is"
                plan.arguments += ["-c:a", "copy"] + (name == "aac" ? ["-bsf:a", "aac_adtstoasc"] : []) // (as TV recordings hold it)
                plan.codecs.append(["aac": "mp4a.40.2", "ac3": "ac-3", "eac3": "ec-3"][name]!)
            case _ where lossless:
                let apple = ProcessInfo.processInfo.environment["P9_FLAC"] != "1"
                plan.sound = "\(apple ? "Apple Lossless" : "FLAC"), \(channels) channels"
                // (FLAC made this way doesn't play in Apple's player; Apple Lossless does.)
                plan.arguments += ["-c:a", apple ? "alac" : "flac", "-strict", "experimental", "-ar", "48000"]
                plan.codecs.append(apple ? "alac" : "fLaC")
            case _ where channels > 2:
                plan.sound = "Dolby Digital Plus 5.1"
                plan.arguments += ["-c:a", "eac3", "-b:a", "640k", "-ac", "6", "-ar", "48000"]
                plan.codecs.append("ec-3")
            default:
                plan.sound = "AAC stereo"
                plan.arguments += ["-c:a", "aac_at", "-b:a", "256k", "-ac", "2", "-ar", "48000"]
                plan.codecs.append("mp4a.40.2")
            }
        } else { plan.sound = "none" }
        let subtitles = streams.filter { $0.codec_type == "subtitle" }
        if let text = subtitles.firstIndex(where: { ["subrip", "ass", "ssa", "mov_text", "webvtt", "text"].contains($0.codec_name ?? "") }) {
            plan.subtitles = text
            plan.words = ["ass", "ssa"].contains(subtitles[text].codec_name) ? "as plain text" : "as text"
        } else { plan.words = subtitles.isEmpty ? "none" : "pictures: not sent" }
        return plan
    }

    /// Makes `seconds` of the film from `start` in `folder`. The stream grows while it's made; `master.m3u8` is written first.
    static func arguments(_ film: String, _ plan: Plan, from start: Double, seconds: Double, into folder: URL) -> [String] {
        ["-v", "error", "-y", "-fflags", "+genpts", "-ss", String(start > 0 && plan.copiesPicture ? start + 0.2 : start), "-i", film, "-t", String(seconds)] + plan.arguments // (ffmpeg looks a little before what it's told)
            + ["-map_chapters", "-1", "-f", "hls", "-hls_time", "6", "-hls_playlist_type", "event", "-hls_segment_type", "fmp4", "-hls_flags", "independent_segments",
               "-hls_fmp4_init_filename", "init.mp4", "-hls_segment_filename", folder.appendingPathComponent("s%05d.m4s").path, folder.appendingPathComponent("media.m3u8").path]
    }

    static func writeMaster(_ film: String, _ plan: Plan, from start: Double, seconds: Double, into folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var words = false
        if let track = plan.subtitles {
            let text = folder.appendingPathComponent("words.vtt")
            let made = try run(ffmpeg, ["-v", "error", "-y", "-ss", String(start), "-i", film, "-t", String(seconds), "-map", "0:s:\(track)", "-c:s", "webvtt", text.path])
            if made.status == 0, let said = try? String(contentsOf: text, encoding: .utf8) {
                words = true
                try said.replacingOccurrences(of: "WEBVTT\n", with: "WEBVTT\nX-TIMESTAMP-MAP=MPEGTS:0,LOCAL:00:00:00.000\n").write(to: text, atomically: true, encoding: .utf8)
                try "#EXTM3U\n#EXT-X-VERSION:7\n#EXT-X-TARGETDURATION:\(Int(seconds.rounded(.up)))\n#EXT-X-PLAYLIST-TYPE:VOD\n#EXTINF:\(seconds),\nwords.vtt\n#EXT-X-ENDLIST\n"
                    .write(to: folder.appendingPathComponent("words.m3u8"), atomically: true, encoding: .utf8)
            }
        }
        let video = plan.video!, rate = (video.r_frame_rate ?? "24/1").split(separator: "/").compactMap { Double($0) }
        var line = "#EXT-X-STREAM-INF:BANDWIDTH=60000000,CODECS=\"\(plan.codecs.joined(separator: ","))\",RESOLUTION=\(video.width ?? 0)x\(video.height ?? 0),VIDEO-RANGE=\(plan.range)"
        if rate.count == 2, rate[1] > 0, rate[0] / rate[1] <= 120 { line += String(format: ",FRAME-RATE=%.3f", rate[0] / rate[1]) }
        if let more = plan.supplemental { line += ",SUPPLEMENTAL-CODECS=\"\(more)\"" }
        if words { line += ",SUBTITLES=\"words\"" }
        let master = ["#EXTM3U", "#EXT-X-VERSION:7", "#EXT-X-INDEPENDENT-SEGMENTS",
                      words ? "#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID=\"words\",NAME=\"Subtitles\",LANGUAGE=\"en\",DEFAULT=YES,AUTOSELECT=YES,URI=\"words.m3u8\"" : nil, line, "media.m3u8", ""].compactMap { $0 }
        try master.joined(separator: "\n").write(to: folder.appendingPathComponent("master.m3u8"), atomically: true, encoding: .utf8)
    }
}
