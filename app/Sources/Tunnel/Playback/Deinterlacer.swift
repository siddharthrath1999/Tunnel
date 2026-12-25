// TV recordings and DVDs (decision D62): each stored picture may be two halves, one with the odd
// lines and one with the even, a fiftieth or sixtieth of a second apart. Shown as they are,
// whatever moves gets edges like a comb. Tunnel makes a whole picture of each half, on the Mac's
// graphics chip, so movement is as smooth as it was on television.
//
// How, for each half: the lines it lacks are in the halves just before and just after it.
//   1. If one of those two fits without a comb, all over the picture, while the other doesn't, it's
//      from the same moment: a film sent as TV, or spread over more halves (telecine) as on American
//      DVDs. Its lines are taken as they are, and the picture comes back exactly.
//   2. Else each missing pixel is taken from the lines before and after in time where it's still,
//      and where it moves from the lines around it, with the finest detail of those before and after.
// Stored pictures that turn out to be whole are handed on untouched.
import CoreMedia
import CoreVideo
import CTunnel
import Metal

/// A decoded picture on its way to the screen.
struct DecodedFrame {
    var image: CVPixelBuffer
    var pts: CMTime
    var duration: CMTime
    /// TN_FIELDS_*: whether it may be two halves, and which comes first.
    var fields: UInt8 = 0
}

/// A decoder's pictures, each of them whole.
final class WholePictures: FrameSource {
    private let decoder: FrameSource
    /// Made for the first picture that comes in halves: most films have none.
    private lazy var deinterlacer = Deinterlacer()
    private var usesDeinterlacer = false
    private var ready: [DecodedFrame] = []
    private var finished = false
    /// Whether the last picture decoded came in halves: there are two to show for each then.
    private(set) var comesInHalves = false

    init(_ decoder: FrameSource) { self.decoder = decoder }

    var waiting: Int { decoder.waiting }
    var failures: Int { decoder.failures }
    var isOver: Bool { decoder.isOver && ready.isEmpty && (finished || !usesDeinterlacer) }
    func finish() { decoder.finish() }

    func flush() {
        decoder.flush()
        ready.removeAll()
        finished = false
        if usesDeinterlacer { deinterlacer?.flush() }
    }

    /// (A little earlier than the target: the first picture shown needs the one before it.)
    private static let lead = CMTime(value: 1, timescale: 10)

    func next(after target: CMTime?, until deadline: CFTimeInterval) -> NextFrame {
        while true {
            if !ready.isEmpty { return .frame(ready.removeFirst()) }
            switch decoder.next(after: usesDeinterlacer ? target.map { $0 - Self.lead } : target, until: deadline) {
            case .frame(let frame):
                comesInHalves = frame.fields != 0
                usesDeinterlacer = usesDeinterlacer || comesInHalves
                guard usesDeinterlacer, let deinterlacer else { return .frame(frame) }
                ready = deinterlacer.take(frame, from: target)
            case .later: return .later
            case .wantsPackets:
                guard decoder.isOver, usesDeinterlacer, !finished else { return .wantsPackets }
                finished = true
                ready = deinterlacer?.finish(from: target) ?? []
                if ready.isEmpty { return .wantsPackets }
            }
        }
    }

    /// For the test report.
    var report: String? {
        guard usesDeinterlacer else { return nil }
        guard let deinterlacer else { return "pictures in halves, shown as they are" }
        return "pictures in halves: \(deinterlacer.takenApart) made into two, \(deinterlacer.whole) whole already"
    }
}

/// Not thread-safe: it belongs to the queue of whoever made it.
final class Deinterlacer {
    private let queue: MTLCommandQueue
    private let compare: MTLComputePipelineState
    private let make: MTLComputePipelineState
    private let textures: CVMetalTextureCache
    private var pool: CVPixelBufferPool?
    private var poolKey: (OSType, Int, Int) = (0, 0, 0)
    /// In how many blocks of the picture the halves don't fit together, for each of the three ways
    /// of joining neighbours: written by the graphics chip.
    private let misfits: MTLBuffer

    private var before: DecodedFrame?
    private var current: DecodedFrame?
    /// For tests: pictures handed on whole, and taken apart.
    private(set) var whole = 0
    private(set) var takenApart = 0

    /// Nil when the Mac's graphics chip won't have it (never seen): films then show as they are.
    init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let misfits = device.makeBuffer(length: 12, options: .storageModeShared) else { return nil }
        var cache: CVMetalTextureCache?
        CVMetalTextureCacheCreate(nil, nil, device, nil, &cache)
        do {
            let library = try device.makeLibrary(source: Self.program, options: nil)
            guard let compare = library.makeFunction(name: "compareHalves"), let make = library.makeFunction(name: "makeWhole"),
                  let cache else { return nil }
            self.compare = try device.makeComputePipelineState(function: compare)
            self.make = try device.makeComputePipelineState(function: make)
            textures = cache
        } catch {
            log("deinterlacing: \(error)")
            return nil
        }
        self.queue = queue
        self.misfits = misfits
    }

    /// Forgets the pictures before a jump.
    func flush() {
        before = nil
        current = nil
    }

    /// Takes the next picture in the order they're shown. One made of halves comes back whole with
    /// the next call: it needs both its neighbours. Those that end by `from` are only remembered.
    func take(_ next: DecodedFrame, from: CMTime?) -> [DecodedFrame] {
        let ready = current.map { whole($0, next: next, from: from) } ?? []
        if let current { before = current }
        guard next.fields == 0 else { current = next; return ready }
        current = nil
        defer { before = next }
        return ready + whole(next, next: nil, from: from)
    }

    /// The film's last picture.
    func finish(from: CMTime?) -> [DecodedFrame] {
        defer { flush() }
        guard let current else { return [] }
        return whole(current, next: nil, from: from)
    }

    private func whole(_ frame: DecodedFrame, next: DecodedFrame?, from: CMTime?) -> [DecodedFrame] {
        // One still on screen as a jump lands is shown.
        func isShown(_ frame: DecodedFrame) -> Bool {
            guard let from, frame.pts.isValid else { return true }
            return frame.pts >= from || (frame.duration.isValid && frame.pts + frame.duration > from)
        }
        var frame = frame
        if let next, !frame.duration.isValid, next.pts > frame.pts { frame.duration = next.pts - frame.pts }
        guard isShown(frame) else { return [] }
        guard frame.fields != 0, frame.pts.isValid, frame.duration.isValid, frame.duration > .zero,
              let halves = takeApart(frame, before: neighbour(before, of: frame), after: neighbour(next, of: frame)) else {
            whole += 1
            return [frame]
        }
        takenApart += 1
        let half = CMTimeMultiplyByRatio(frame.duration, multiplier: 1, divisor: 2)
        let middle = frame.pts + half
        return [DecodedFrame(image: halves.0, pts: frame.pts, duration: half),
                DecodedFrame(image: halves.1, pts: middle, duration: frame.pts + frame.duration - middle)].filter(isShown)
    }

    /// `other`, if it's really next to `frame`: the same kind of picture, with none missing between.
    private func neighbour(_ other: DecodedFrame?, of frame: DecodedFrame) -> CVPixelBuffer {
        guard let other, CVPixelBufferGetPixelFormatType(other.image) == CVPixelBufferGetPixelFormatType(frame.image),
              CVPixelBufferGetWidth(other.image) == CVPixelBufferGetWidth(frame.image),
              CVPixelBufferGetHeight(other.image) == CVPixelBufferGetHeight(frame.image),
              abs((other.pts - frame.pts).seconds) < frame.duration.seconds * 1.6 else { return frame.image }
        return other.image
    }

    // MARK: On the graphics chip

    /// What the program below is told (the same layout there).
    private struct Settings {
        var firstLine: UInt32 // the first line of the half being made whole: 0 or 1
        var isSecond: UInt32 // the half that comes second
        var same: UInt32 // the half before (1) or after (2) is from the same moment; else 0
    }

    private static let blockSize = 16

    /// Both halves of `frame` as whole pictures; nil when it is one already.
    private func takeApart(_ frame: DecodedFrame, before: CVPixelBuffer, after: CVPixelBuffer) -> (CVPixelBuffer, CVPixelBuffer)? {
        guard CVPixelBufferGetPlaneCount(frame.image) == 2, let format = Self.formats(frame.image) else { return nil }
        let pictures = [before, frame.image, after]
        let luma = pictures.compactMap { texture($0, plane: 0, format.0) }, chroma = pictures.compactMap { texture($0, plane: 1, format.1) }
        guard luma.count == 3, chroma.count == 3 else { return nil }
        let firstLine: UInt32 = frame.fields == UInt8(TN_FIELDS_BOTTOM_FIRST) ? 1 : 0

        // 1. How well the halves fit together, block by block.
        let counts = misfits.contents().bindMemory(to: UInt32.self, capacity: 3)
        for i in 0..<3 { counts[i] = 0 }
        guard let commands = queue.makeCommandBuffer(), let encoder = commands.makeComputeCommandEncoder() else { return nil }
        encoder.setComputePipelineState(compare)
        var settings = Settings(firstLine: firstLine, isSecond: 0, same: 0)
        encoder.setBytes(&settings, length: MemoryLayout<Settings>.stride, index: 0)
        encoder.setBuffer(misfits, offset: 0, index: 1)
        for i in 0..<3 { encoder.setTexture(luma[i].1, index: i) }
        encoder.setThreadgroupMemoryLength(16, index: 0)
        let blocks = MTLSize(width: (luma[1].1.width + Self.blockSize - 1) / Self.blockSize,
                             height: (luma[1].1.height + Self.blockSize - 1) / Self.blockSize, depth: 1)
        encoder.dispatchThreadgroups(blocks,
                                     threadsPerThreadgroup: MTLSize(width: Self.blockSize, height: Self.blockSize, depth: 1))
        encoder.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        guard commands.status == .completed else { return nil }
        /// Whether one way of joining fits all over the picture while another doesn't.
        func fits(_ one: UInt32, unlike other: UInt32) -> Bool { one * 4 < other }
        let (earlier, own, later) = (counts[0], counts[1], counts[2])
        if own == 0 || fits(own, unlike: min(earlier, later)) { return nil }
        // (A film's picture may be spread over three halves, so it can fit both ways. Right after a
        // cut anything fits better than the other side, so then it has to fit all but perfectly.)
        if fits(2 * own, unlike: max(earlier, later)), Int(own) * 40 < blocks.width * blocks.height { return nil }
        /// For each half: which of its neighbours is from the same moment.
        let same: [UInt32] = [fits(earlier, unlike: own) ? 1 : 0, fits(later, unlike: own) ? 2 : 0]

        // 2. A whole picture from each half.
        guard let first = makeBuffer(like: frame.image), let second = makeBuffer(like: frame.image),
              let commands = queue.makeCommandBuffer(), let encoder = commands.makeComputeCommandEncoder() else { return nil }
        encoder.setComputePipelineState(make)
        var kept: [CVMetalTexture] = [] // (until the chip is done)
        for (n, buffer) in [first, second].enumerated() {
            for (plane, sources) in [luma, chroma].enumerated() {
                guard let target = texture(buffer, plane: plane, plane == 0 ? format.0 : format.1) else { return nil }
                kept.append(target.0)
                let size = target.1
                var settings = Settings(firstLine: n == 0 ? firstLine : 1 - firstLine, isSecond: UInt32(n), same: same[n])
                encoder.setBytes(&settings, length: MemoryLayout<Settings>.stride, index: 0)
                for i in 0..<3 { encoder.setTexture(sources[i].1, index: i) }
                encoder.setTexture(size, index: 3)
                encoder.dispatchThreads(MTLSize(width: size.width, height: size.height, depth: 1),
                                        threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1))
            }
        }
        encoder.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        withExtendedLifetime((luma, chroma, kept)) {}
        guard commands.status == .completed else { return nil }
        return (first, second)
    }

    /// The two planes' formats, for the kinds of picture the decoders make.
    private static func formats(_ image: CVPixelBuffer) -> (MTLPixelFormat, MTLPixelFormat)? {
        switch CVPixelBufferGetPixelFormatType(image) {
        case kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
             kCVPixelFormatType_422YpCbCr8BiPlanarVideoRange, kCVPixelFormatType_422YpCbCr8BiPlanarFullRange,
             kCVPixelFormatType_444YpCbCr8BiPlanarVideoRange, kCVPixelFormatType_444YpCbCr8BiPlanarFullRange:
            (.r8Unorm, .rg8Unorm)
        case kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange, kCVPixelFormatType_420YpCbCr10BiPlanarFullRange,
             kCVPixelFormatType_422YpCbCr10BiPlanarVideoRange, kCVPixelFormatType_422YpCbCr10BiPlanarFullRange,
             kCVPixelFormatType_444YpCbCr10BiPlanarVideoRange, kCVPixelFormatType_444YpCbCr10BiPlanarFullRange:
            (.r16Unorm, .rg16Unorm)
        default: nil
        }
    }

    private func texture(_ image: CVPixelBuffer, plane: Int, _ format: MTLPixelFormat) -> (CVMetalTexture, MTLTexture)? {
        var made: CVMetalTexture?
        let usage = [kCVMetalTextureUsage: MTLTextureUsage([.shaderRead, .shaderWrite]).rawValue] as CFDictionary
        CVMetalTextureCacheCreateTextureFromImage(nil, textures, image, usage, format, CVPixelBufferGetWidthOfPlane(image, plane),
                                                  CVPixelBufferGetHeightOfPlane(image, plane), plane, &made)
        guard let made, let texture = CVMetalTextureGetTexture(made) else { return nil }
        return (made, texture)
    }

    private func makeBuffer(like image: CVPixelBuffer) -> CVPixelBuffer? {
        let key = (CVPixelBufferGetPixelFormatType(image), CVPixelBufferGetWidth(image), CVPixelBufferGetHeight(image))
        if pool == nil || poolKey != key {
            pool = makePixelBufferPool(key.0, width: key.1, height: key.2)
            poolKey = key
        }
        guard let pool else { return nil }
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
        if let buffer {
            CVBufferRemoveAllAttachments(buffer)
            CVBufferPropagateAttachments(image, buffer)
        }
        return buffer
    }

    /// Times and lines: the halves in the order they're shown are a (the picture before's second),
    /// b and c (this picture's), d (the next one's first). Lines are counted from the top.
    private static let program = """
    #include <metal_stdlib>
    using namespace metal;

    struct Settings { uint firstLine; uint isSecond; uint same; };
    typedef texture2d<float, access::read> Picture;

    constant int blockSize = \(blockSize);
    /// A step between lines smaller than this can't be seen as a comb.
    constant float combStep = 10.0 / 255.0;
    /// A block with no more combed pixels than this fits together.
    constant uint fits = 4;

    static float4 at(Picture picture, int2 p) {
        int2 most = int2(picture.get_width(), picture.get_height()) - 1;
        // (Past an edge: the nearest line of the same half.)
        if (p.y < 0) p.y += 2 * ((1 - p.y) / 2);
        if (p.y > most.y) p.y -= 2 * ((p.y - most.y + 1) / 2);
        p.x = clamp(p.x, 0, most.x);
        return picture.read(uint2(p));
    }

    /// Whether anything moves here: the same lines, one picture earlier and later.
    static bool moves(Picture before, Picture now, Picture after, int2 p) {
        float most = 0;
        for (int y = -1; y <= 1; y++) {
            float n = at(now, p + int2(0, y)).r;
            most = max(most, max(abs(n - at(before, p + int2(0, y)).r), abs(n - at(after, p + int2(0, y)).r)));
        }
        return most > 6.0 / 255.0;
    }

    /// Whether a line stands out from both the lines around it, more than they do from each other.
    static uint isCombed(float above, float line, float below) {
        float up = line - above, down = line - below;
        return up * down > 0 && min(abs(up), abs(down)) > combStep + 0.5 * abs(above - below) ? 1 : 0;
    }

    /// Counts the combed pixels in a block for the three ways of joining neighbouring halves:
    /// a with b, b with c, and c with d.
    kernel void compareHalves(constant Settings &settings [[buffer(0)]], device atomic_uint *misfits [[buffer(1)]],
                              Picture before [[texture(0)]], Picture now [[texture(1)]], Picture after [[texture(2)]],
                              uint2 pixel [[thread_position_in_grid]], uint index [[thread_index_in_threadgroup]],
                              threadgroup atomic_uint *counts [[threadgroup(0)]]) {
        if (index == 0) { for (int i = 0; i < 3; i++) atomic_store_explicit(&counts[i], 0, memory_order_relaxed); }
        threadgroup_barrier(mem_flags::mem_threadgroup);
        int2 p = int2(pixel);
        if (pixel.x < now.get_width() && pixel.y < now.get_height() && moves(before, now, after, p)) {
            bool first = (pixel.y & 1) == settings.firstLine; // a line of b, else of c
            float n0 = at(now, p + int2(0, -1)).r, n1 = at(now, p).r, n2 = at(now, p + int2(0, 1)).r;
            atomic_fetch_add_explicit(&counts[1], isCombed(n0, n1, n2), memory_order_relaxed);
            if (first) { // b's own line, with a's or d's around it... (d joins c on the other lines)
                atomic_fetch_add_explicit(&counts[0], isCombed(at(before, p + int2(0, -1)).r, n1, at(before, p + int2(0, 1)).r), memory_order_relaxed);
                atomic_fetch_add_explicit(&counts[2], isCombed(n0, at(after, p).r, n2), memory_order_relaxed);
            } else {
                atomic_fetch_add_explicit(&counts[0], isCombed(n0, at(before, p).r, n2), memory_order_relaxed);
                atomic_fetch_add_explicit(&counts[2], isCombed(at(after, p + int2(0, -1)).r, n1, at(after, p + int2(0, 1)).r), memory_order_relaxed);
            }
        }
        threadgroup_barrier(mem_flags::mem_threadgroup);
        if (index == 0) {
            for (int i = 0; i < 3; i++)
                if (atomic_load_explicit(&counts[i], memory_order_relaxed) > fits) atomic_fetch_add_explicit(&misfits[i], 1, memory_order_relaxed);
        }
    }

    /// How far to each side movement is looked for. (In lettering that slides by, one letter's
    /// strokes can stand just where another's were: a pixel alone would seem still.)
    constant int columns[7] = { 0, -1, 1, -3, 3, -6, 6 };

    static float larger(float4 colour) { return max(colour.r, colour.g); }

    kernel void makeWhole(constant Settings &settings [[buffer(0)]],
                          Picture before [[texture(0)]], Picture now [[texture(1)]], Picture after [[texture(2)]],
                          texture2d<float, access::write> target [[texture(3)]], uint2 pixel [[thread_position_in_grid]]) {
        int2 p = int2(pixel);
        if ((pixel.y & 1) == settings.firstLine) { target.write(now.read(pixel), pixel); return; }
        // The halves before and after this one, which hold the missing line.
        Picture first = settings.isSecond ? now : before, second = settings.isSecond ? after : now;
        float4 earlier = at(first, p), later = at(second, p);

        // 1. One of them is from the same moment.
        if (settings.same != 0) { target.write(settings.same == 2 ? later : earlier, pixel); return; }

        // 2. If nothing moves: the two together. If it does: the lines around it, and what the other
        // two halves say of detail finer than those can hold, within what the lines around it allow.
        float4 still = 0.5 * (earlier + later);
        float4 above = at(now, p + int2(0, -1)), below = at(now, p + int2(0, 1));
        float4 detail = 0.25 * still - 0.0625 * (at(first, p + int2(0, -2)) + at(first, p + int2(0, 2))
                                                 + at(second, p + int2(0, -2)) + at(second, p + int2(0, 2)));
        float4 moving = clamp(0.5 * (above + below) + detail, min(above, below) - 0.03, max(above, below) + 0.03);
        float loss = larger(abs(moving - still));
        if (loss < 1.5 / 255.0) { target.write(0.5 * (moving + still), pixel); return; } // (either will do)

        // Movement: between the halves on either side, and between this one and those that hold the
        // same lines as it does. It counts for more the less there is to lose.
        float motion = 0, plenty = 0.3 * loss + 1.0 / 255.0;
        for (int i = 0; i < 7 && motion < plenty; i++) {
            int x = columns[i];
            float4 up = at(now, p + int2(x, -1)), down = at(now, p + int2(x, 1));
            motion = max(motion, larger(abs(at(first, p + int2(x, 0)) - at(second, p + int2(x, 0)))));
            motion = max(motion, max(larger(abs(up - at(before, p + int2(x, -1)))), larger(abs(down - at(before, p + int2(x, 1))))));
            motion = max(motion, max(larger(abs(up - at(after, p + int2(x, -1)))), larger(abs(down - at(after, p + int2(x, 1))))));
        }
        float share = smoothstep(0.1, 0.3, max(motion - 1.0 / 255.0, 0.0) / loss);
        target.write(mix(still, moving, share), pixel);
    }
    """
}
