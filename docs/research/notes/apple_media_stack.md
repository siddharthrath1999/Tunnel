# Apple media frameworks for a custom video player engine on Apple silicon Macs (macOS 26–27, as of 12 Dec 2026)

Scope and method: these notes cover the Apple APIs that a custom player needs: a Rust engine that uses FFmpeg for demuxing and fallback decoding, with a Swift/SwiftUI app on top. Minimum-OS and deprecation data was read directly from Apple's documentation JSON (the data behind developer.apple.com/documentation) on 11–12 Dec 2026. The other sources are WWDC21–WWDC26 session pages, Apple Newsroom and Support spec pages, and the FFmpeg, WebKit and mpv sources. A few third-party projects are also used, and they are flagged where they appear. The shared web-search budget ran out partway through, so later items rely on direct page fetches only. Unknowns are listed under each "Gaps" heading. "min macOS X" means the first macOS release listed in Apple's documentation.

## 1. AVSampleBufferDisplayLayer / AVSampleBufferVideoRenderer, AVSampleBufferRenderSynchronizer, AVSampleBufferAudioRenderer

### Takeaway
The "sample-buffer" stack is the right core for a custom engine:
- It accepts both compressed and decoded frames.
- It decodes, displays, tone-maps HDR and keeps audio and video in sync against one timebase.
- It supports Picture in Picture and can report frames shown in a power-efficient full-screen mode without compositing.

The biggest change is in macOS 27. Apple deprecated the classic `enqueue`/`isReadyForMoreMediaData`/`requestMediaDataWhenReady`/`flush` API (the `AVQueuedSampleBufferRendering` protocol) in favour of a Swift-concurrency **Receiver** API that you get from the synchronizer. An app that supports macOS 26 therefore needs two code paths: the old API on 26 and Receivers on 27 and later.

### Cited Findings
**Core classes (min OS)**
- `AVSampleBufferDisplayLayer` (min macOS 10.8) is "An object that displays compressed or uncompressed video frames." Its relevant properties are:
  - `controlTimebase` and `videoGravity` (10.8)
  - `preventsCapture` and `preventsDisplaySleepDuringVideoPlayback` (10.15)
  - `isOutputObscuredDueToInsufficientExternalProtection` (11.3)
  - `isReadyForDisplay` (14.4)
  - `preventsAutomaticBackgroundingDuringVideoPlayback` (visionOS only)

  — [AVSampleBufferDisplayLayer](https://developer.apple.com/documentation/avfoundation/avsamplebufferdisplaylayer)
- Since macOS 14 the layer exposes `sampleBufferRenderer`, an `AVSampleBufferVideoRenderer` (min macOS 14.0), "An object that enqueues video sample buffers for rendering" — [sampleBufferRenderer](https://developer.apple.com/documentation/avfoundation/avsamplebufferdisplaylayer/samplebufferrenderer), [AVSampleBufferVideoRenderer](https://developer.apple.com/documentation/avfoundation/avsamplebuffervideorenderer)
- APIs added to `AVSampleBufferVideoRenderer` after it shipped:
  - macOS 14.0: `requiresFlushToResumeDecoding` (with a change notification) and `flush(removingDisplayedImage:completionHandler:)`. Both are deprecated in 27.
  - macOS 14.4: `displayedPixelBuffer()`, `presentationTimeExpectation`, `expectMinimumUpcomingSampleBufferPresentationTime:`, `expectMonotonicallyIncreasingUpcomingSampleBufferPresentationTimes` and `resetUpcomingSampleBufferPresentationTimeExpectations`. `PresentationTimeExpectation` is described as "Options that specify the expected presentation time stamps of enqueue samples."
  - macOS 14.4: `loadVideoPerformanceMetrics(completionHandler:)`.
  - macOS 26.0: `recommendedPixelBufferAttributes`.

  — [AVSampleBufferVideoRenderer](https://developer.apple.com/documentation/avfoundation/avsamplebuffervideorenderer)
- `recommendedPixelBufferAttributes` (min macOS 26) gives "Recommended pixel buffer attributes for optimal performance when using CMSampleBuffers containing CVPixelBuffers". The dictionary "does not contain all of the attributes needed for creating pixel buffers. Use `CVPixelBufferCreateResolvedAttributesDictionary()`" to merge it with your own attributes — [recommendedPixelBufferAttributes](https://developer.apple.com/documentation/avfoundation/avsamplebuffervideorenderer/recommendedpixelbufferattributes-6326f)
- `AVVideoPerformanceMetrics` (min macOS 14.4) provides:
  - `totalNumberOfFrames`
  - `numberOfDroppedFrames`, defined as frames dropped "prior to decoding or from missing the display deadline"
  - `numberOfCorruptedFrames`
  - `totalAccumulatedFrameDelay`
  - `numberOfFramesDisplayedUsingOptimizedCompositing`, defined as "The total number of full screen frames rendered in a special power-efficient mode that didn't require compositing"

  This is the only documented hook into the direct-to-display path — [AVVideoPerformanceMetrics](https://developer.apple.com/documentation/avfoundation/avvideoperformancemetrics)
- `AVSampleBufferAudioRenderer` (min macOS 10.13) is "An object used to decompress audio and play compressed or uncompressed audio". The docs add: "You must add an instance of this class to an AVSampleBufferRenderSynchronizer before queuing the first sample buffer." Its properties are:
  - `audioTimePitchAlgorithm` (10.13)
  - `audioOutputDeviceUniqueID` (macOS only, 10.13)
  - `allowedAudioSpatializationFormats` (macOS 12.0)
  - `volume` and `isMuted`
  - `flush(fromSourceTime:completionHandler:)` (10.13, deprecated in 27)

  — [AVSampleBufferAudioRenderer](https://developer.apple.com/documentation/avfoundation/avsamplebufferaudiorenderer)
- Time-pitch algorithms for rate changes (all min macOS 10.9):
  - `.spectral`: "highest-quality … suitable for music".
  - `.timeDomain`: "modest quality … suitable for voice".
  - `.varispeed`: "doesn't perform pitch correction".
  - `.lowQualityZeroLatency` is deprecated ("Use timeDomain instead") and isn't listed for macOS.

  — [AVAudioTimePitchAlgorithm](https://developer.apple.com/documentation/avfoundation/avaudiotimepitchalgorithm)
- `AVSampleBufferRenderSynchronizer` (min macOS 10.13) provides:
  - `setRate(_:time:)` (10.13)
  - `currentTime()` and `rateDidChangeNotification` (10.14)
  - `setRate(_:time:atHostTime:)` and `delaysRateChangeUntilHasSufficientMediaData` (11.3)
  - `timebase`, plus periodic and boundary time observers
  - `intendedSpatialAudioExperience`, which is **visionOS 26 only**

  — [AVSampleBufferRenderSynchronizer](https://developer.apple.com/documentation/avfoundation/avsamplebufferrendersynchronizer)
- `hasSufficientMediaDataForReliablePlaybackStart` (min macOS 11.3) on both renderers is deprecated in 27. The note says: "For smooth playback, attach the renderer to a render synchronizer and set the synchronizer's delaysRateChangeUntilHasSufficientMediaData" — [AVSampleBufferVideoRenderer](https://developer.apple.com/documentation/avfoundation/avsamplebuffervideorenderer)

**macOS 27: Receiver API (all min macOS 27.0, also iOS, tvOS and visionOS 27)**
- `AVSampleBufferRenderSynchronizer.sampleBufferReceiver(adding:)` has overloads for audio and video renderers. It "Adds a renderer to the list of renderers under the synchronizer's control and returns a sample buffer receiver to enqueue samples". It comes with `removeReceiver(_:at:)` — [AVSampleBufferRenderSynchronizer](https://developer.apple.com/documentation/avfoundation/avsamplebufferrendersynchronizer)
- `AVSampleBufferVideoRenderer.Receiver` has these members:
  - `enqueue(_:)`, which "Suspends until the receiver is ready for more media data, then enqueues a sample buffer"
  - `enqueueImmediately(_:)`
  - `flush()`
  - `flush(removingDisplayedImage:)`, which suspends until the flush completes
  - `renderingEventsAfterFinishedEnqueuing`

  — [AVSampleBufferVideoRenderer.Receiver](https://developer.apple.com/documentation/avfoundation/avsamplebuffervideorenderer/receiver)
- `EnqueueResult` has these cases: `.enqueued`, `.enqueuedWithDecodeFailures(_:)`, `.cancelledDueToFlush`, `.cancelledDueToFlushRequiredToResume(_:)` and `.cancelledDueToError(_:)` — [EnqueueResult](https://developer.apple.com/documentation/avfoundation/avsamplebuffervideorenderer/receiver/enqueueresult). The video `RenderingEvent` cases are `.didFailToDecode(_:)`, `.failed(_:)` and `.requiresFlushToResumeDecoding(_:)` — [RenderingEvent](https://developer.apple.com/documentation/avfoundation/avsamplebuffervideorenderer/receiver/renderingevent)
- `AVSampleBufferAudioRenderer.Receiver` has these members:
  - `enqueue(_:)`, `enqueueImmediately(_:)` and `flush()`
  - `flush(fromSourceTime:)`, which "suspends until the flush is completed"
  - `RenderingEvent` cases `.failed`, `.outputConfigurationChanged` and `.wasFlushedAutomatically(at:)`
  - `SuggestedFlushReason` cases `.outputConfigurationChanged` and `.wasFlushedAutomatically(at:)`

  — [Audio Receiver](https://developer.apple.com/documentation/avfoundation/avsamplebufferaudiorenderer/receiver), [SuggestedFlushReason](https://developer.apple.com/documentation/avfoundation/avsamplebufferaudiorenderer/receiver/suggestedflushreason)
- **Deprecated in macOS 27** (and in iOS, tvOS and visionOS 27):
  - The `AVQueuedSampleBufferRendering` protocol: "Use an AVSampleBufferVideoRenderer or AVSampleBufferAudioRenderer with a render synchronizer instead".
  - On both renderers: `enqueue(_:)`, `flush()`, `requestMediaDataWhenReady(on:using:)`, `status`, `error`, `didFailToDecodeNotification` and `requiresFlushToResumeDecoding*`.
  - `isReadyForMoreMediaData`: "use the receiver's enqueue(_:) async method on its own detached Task to suspend until it is ready".
  - `stopRequestingMediaData()`: "Cancel the receiver's Task instead".
  - On the synchronizer: `addRenderer(_:)`, `removeRenderer(_:at:completionHandler:)` and `renderers` ("Accessing non-Sendable renderers concurrently risks causing data races").

  — [AVQueuedSampleBufferRendering](https://developer.apple.com/documentation/avfoundation/avqueuedsamplebufferrendering), [AVSampleBufferVideoRenderer](https://developer.apple.com/documentation/avfoundation/avsamplebuffervideorenderer), [AVSampleBufferAudioRenderer](https://developer.apple.com/documentation/avfoundation/avsamplebufferaudiorenderer), [AVSampleBufferRenderSynchronizer](https://developer.apple.com/documentation/avfoundation/avsamplebufferrendersynchronizer)
- A third-party developer reports three things about the Receiver API, all unverified:
  - It is Swift-only and absent from the C/Obj-C headers.
  - It doesn't compile with the Xcode 26.6 SDK.
  - The audio receiver's `flush(fromSourceTime:)` is async and returns `Bool`.

  — [AudioPlaybackKit issue #190](https://github.com/timusus/AudioPlaybackKit/issues/190)

**HDR and other users**
- Apple's Metal HDR article states: "In macOS, you can play some forms of HDR video content with AVFoundation APIs such as AVPlayerLayer or AVSampleBufferDisplayLayer. Those APIs handle all color management and tone mapping required to display HDR content, even on SDR displays." — [Displaying HDR content in a Metal layer](https://developer.apple.com/documentation/metal/displaying-hdr-content-in-a-metal-layer)
- mpv's `avfoundation` audio output is built on `AVSampleBufferAudioRenderer` and "supports spatial audio". The manual warns: "Turning on spatial audio may hang the playback if mpv is not started out of the bundle." — [mpv ao.rst](https://github.com/mpv-player/mpv/blob/master/DOCS/man/ao.rst)
- Picture in Picture with this layer: `AVPictureInPictureController.ContentSource(sampleBufferDisplayLayer:playbackDelegate:)` (min macOS 12). Details are in section 5 — [ContentSource](https://developer.apple.com/documentation/avkit/avpictureinpicturecontroller/contentsource-swift.class)

### Inferences
- The engine can feed frames to the layer in three ways:
  - **A. Compressed passthrough (preferred).** The Rust demuxer wraps each packet as a `CMSampleBuffer` whose `CMVideoFormatDescription` carries `hvcC`/`avcC`/`av1C`/`dvcC` in its sample-description extension atoms. The layer then decodes through VideoToolbox, handles HDR and Dolby Vision metadata and tone mapping, and can use optimized compositing.
  - **B. Decoded frames.** FFmpeg (the VideoToolbox hwaccel or software) produces IOSurface-backed `CVPixelBuffer`s, which you wrap in `CMSampleBuffer`s and enqueue. On macOS 26 and later, create the buffers using `recommendedPixelBufferAttributes`.
  - **C. Custom Metal path.** Needed for shaders, AI upscaling or HDR subtitle compositing. See section 2 for EDR.
- **Threading.**
  - On macOS 26, give each renderer a serial dispatch queue and use `requestMediaDataWhenReady(on:using:)`.
  - On macOS 27, run one detached Task per Receiver that awaits `enqueue(_:)`.
  - The Rust side owns demux and decode threads and hands sample buffers across a thin Swift shim. If the Receiver API really is Swift-only, Rust cannot call it directly.
- **Seeking.**
  1. Pause with `setRate(0, time:)`.
  2. Flush both renderers. Optionally keep the displayed image to avoid a black flash.
  3. Enqueue from the preceding keyframe, marking pre-target frames as do-not-display. The `kCMSampleAttachmentKey_DoNotDisplay` attachment key was not re-verified in this pass.
  4. Set the rate back to 1 with `delaysRateChangeUntilHasSufficientMediaData` set.
  5. Use the 14.4 presentation-time-expectation hints after a seek.
- **Playback speed.** Set `synchronizer.rate`. Use `timeDomain` for dialogue at 1.25–2× and `spectral` for music, or `varispeed` if you don't want pitch correction.
- **Audio track switching.** Use the audio renderer's `flush(fromSourceTime:)` to splice in the new track without touching video.
- **QA.** Use `loadVideoPerformanceMetrics` to check dropped frames, frame delay and optimized compositing.
- `AVSampleBufferDisplayLayer` adopts `AVQueuedSampleBufferRendering`. The layer's own `enqueue` and `flush` therefore inherit the macOS 27 deprecation. This is inferred from the protocol deprecation; the layer's own pages weren't checked.

### Gaps
- Whether the macOS 27 Receiver API is visible to Obj-C or C. Only the third-party issue says it isn't; check the Xcode 27 SDK headers.
- No document lists which compressed codecs `AVSampleBufferDisplayLayer` accepts on macOS. Presumably it accepts whatever VideoToolbox can decode, including supplemental VP9 and AV1 on M3 and later.
- When "optimized compositing" engages (full screen only? with subtitle or HUD layers on top?) isn't documented.
- No WWDC26 session dedicated to the Receiver API was found. Only the API reference exists.

## 2. Dolby Vision, HDR10/HLG/HDR10+ and EDR on the Mac (including feeding DV from MKV)

### Takeaway
Apple lists Dolby Vision, HDR10+/HDR10 and HLG playback for current Macs. However, its public specification only codifies Dolby Vision **Profile 5** (`dvh1`). It adds Profile 10 (AV1) for iOS, and signals **8.1/8.4** (and 10.1/10.4) only as "supplemental" codecs layered on an HDR10 or HLG base. **Profile 7 is not supported** on Apple devices; the workaround is converting it to 8.1 (drop the enhancement layer, rewrite the RPU).

To get real Dolby Vision display mapping from an MKV, pass compressed `dvh1` (or `hvc1`) sample buffers that carry the DV configuration record to `AVSampleBufferDisplayLayer`. A custom Metal path can do HDR10/HLG EDR with static metadata, but not Dolby Vision unless you implement DV reshaping yourself.

### Cited Findings
**Platform support**
- MacBook Pro with M5 Pro/Max: video playback "Supported formats include HEVC, H.264, AV1, and ProRes" and "HDR with Dolby Vision, HDR10+/HDR10, and HLG" — [Apple Support: MacBook Pro (14-inch, M5 Pro or M5 Max) Tech Specs](https://support.apple.com/en-us/126318)
- Core Media defines `kCMVideoCodecType_DolbyVisionHEVC` ("Dolby Vision HEVC format"). The availability field is blank in the docs JSON. The documented video codec constants include H.263, H.264, HEVC, HEVCWithAlpha, DolbyVisionHEVC, AV1, VP9, MPEG-1/2/4, ProRes, ProRes RAW and JPEG XL. They include **no Dolby-Vision-AV1 constant and no VVC/H.266 constant** — [kCMVideoCodecType_DolbyVisionHEVC](https://developer.apple.com/documentation/coremedia/kcmvideocodectype_dolbyvisionhevc), [Video codec constants](https://developer.apple.com/documentation/coremedia/video-codec-constants)
- Apple's HLS authoring specification (latest revision 2025-06-26):
  - Rule 1.7: HDR HEVC "MUST be HDR10, HLG, or Dolby Vision".
  - Rule 1.9: Dolby Vision "MUST be Profile 5 (single layer 10-bit HEVC) and less than or equal to Level 7".
  - iOS amendment 1.9a: "Profile 5 … or Profile 10 (single layer 10-bit AV1) and less than or equal to Level 9".
  - Rule 1.10: prefer `dvh1` (parameter sets in the sample description) over `dvhe`.
  - Rule 1.8: HDR10 SEI static metadata should be in `hvcC`.
  - Dolby Vision 8.1/8.4/10.1/10.4 go in `SUPPLEMENTAL-CODECS`, with the base layer in `CODECS`. Examples:
    - 8.1: `CODECS=hvc1.2.4.L150`, `SUPPLEMENTAL-CODECS=dvh1.08.06/db1p`, `VIDEO-RANGE=PQ`
    - 8.4: `dvh1.08.07/db4h` with HLG
    - 10.4: `dav1.10.09/db4h`
  - HDR10+ is signalled by the `cdm4` brand.
  - AV1 must be at or below Level 6.2 and in fMP4.
  - visionOS stereo must use Profile 20 (MV-HEVC).

  — [HLS authoring specification for Apple devices](https://developer.apple.com/documentation/http-live-streaming/hls-authoring-specification-for-apple-devices)
- How WebKit checks Dolby Vision support:
  1. It maps DV streams to an HEVC (or H.264) decoder instance.
  2. It reads `kVTDolbyVisionDecoderCapability_SupportedProfiles`, `…SupportedLevels` and `…IsHardwareAccelerated` from `VTCopyHEVCDecoderCapabilitiesDictionary()`.
  3. It only accepts HDR DV profiles 4, 5, 7 and 8. The code comment reads: "Platform supports HDR playback of HEVC Main10 Profile, which is signalled by DoVi profiles 4, 5, 7, & 8."

  — [WebKit HEVCUtilitiesCocoa.mm](https://github.com/WebKit/WebKit/blob/main/Source/WebCore/platform/graphics/cocoa/HEVCUtilitiesCocoa.mm). `VTCopyHEVCDecoderCapabilitiesDictionary` has **no public Apple documentation page** (404 when queried 11 Dec 2026). WebKit loads it through its PAL soft-linking layer, so treat it as private SPI.
- Infuse developer (Firecore staff), 30 Nov 2024: "Apple devices do not currently support Profile 7". On 16 Dec 2024, on playing DV7 using only the RPU: "Unfortunately, this is not possible at this time." — [Firecore community thread](https://community.firecore.com/t/dolby-vision-profile-7-8-support-ts-mkv-files/19713?page=91)
- lumen-player, an open-source tvOS player (third-party):
  - It remuxes MKV to local HLS for `AVPlayer` to keep the system HDR and spatial-audio pipeline.
  - It "signals dvh1/hvc1" and carries the `dvcC`/`dvvC` box through.
  - It converts Profile 7 to 8.1 by dropping enhancement-layer NAL units and rewriting the RPU as single-layer with libdovi. This is "not yet checked against a real Dolby Vision display".
  - Without the conversion its remux engine "refuses profile 7 outright".
  - Its FFmpeg engine reports Dolby Vision to the system as HDR10.

  — [lumen-player README](https://github.com/kristofferR/lumen-player)
- DV7toDV8 is a macOS batch utility that converts Profile 7 to 8.1 ahead of time using MKVToolNix. It's an offline tool, not a playback-time one — [DV7toDV8](https://github.com/nekno/DV7toDV8)

**Format-description and metadata plumbing (min macOS)**
- `kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms` (10.7) is where codec config atoms such as `hvcC`, `av1C`, `dvcC` and `dvvC` go — [doc](https://developer.apple.com/documentation/coremedia/kcmformatdescriptionextension_sampledescriptionextensionatoms). Developers show `av1C` being supplied this way for `VTDecompressionSession` — [Apple Developer Forums 739953](https://developer.apple.com/forums/thread/739953)
- Static HDR metadata:
  - `kCMFormatDescriptionExtension_MasteringDisplayColorVolume` and `…ContentLightLevelInfo` (10.13)
  - `…AmbientViewingEnvironment` (12.0)
  - PQ and HLG transfer functions (10.13)

  — [MDCV](https://developer.apple.com/documentation/coremedia/kcmformatdescriptionextension_masteringdisplaycolorvolume), [CLL](https://developer.apple.com/documentation/coremedia/kcmformatdescriptionextension_contentlightlevelinfo), [AVE](https://developer.apple.com/documentation/coremedia/kcmformatdescriptionextension_ambientviewingenvironment), [PQ](https://developer.apple.com/documentation/corevideo/kcvimagebuffertransferfunction_smpte_st_2084_pq), [HLG](https://developer.apple.com/documentation/corevideo/kcvimagebuffertransferfunction_itu_r_2100_hlg)
- Dynamic HDR metadata: `kCMSampleAttachmentKey_HDR10PlusPerFrameData` (13.0) and `kVTDecompressionPropertyKey_PropagatePerFrameHDRDisplayMetadata` (11.0) — [HDR10+ attachment](https://developer.apple.com/documentation/coremedia/kcmsampleattachmentkey_hdr10plusperframedata), [PropagatePerFrameHDRDisplayMetadata](https://developer.apple.com/documentation/videotoolbox/kvtdecompressionpropertykey_propagateperframehdrdisplaymetadata)
- `AVPlayer.eligibleForHDRPlayback` (10.15). `availableHDRModes` is **deprecated in 26** in favour of it — [eligibleForHDRPlayback](https://developer.apple.com/documentation/avfoundation/avplayer/eligibleforhdrplayback), [availableHDRModes](https://developer.apple.com/documentation/avfoundation/avplayer/availablehdrmodes)

**EDR rendering (custom Metal path)**
- How EDR works on macOS:
  - EDR is display-referred.
  - The usable range "adapts to the capabilities of the display and its current brightness setting". Lowering brightness usually increases headroom.
  - Pro Display XDR-class displays always have headroom.
  - At maximum brightness on non-HDR displays, extended range may equal SDR.

  — [Displaying HDR content in a Metal layer](https://developer.apple.com/documentation/metal/displaying-hdr-content-in-a-metal-layer)
- `NSScreen` headroom properties:
  - `maximumExtendedDynamicRangeColorComponentValue` (10.11) is the current headroom.
  - `maximumPotentialExtendedDynamicRangeColorComponentValue` (10.15) is fixed when the `NSScreen` object is created. A value above 1.0 means EDR is supported, and the actual maximum "might be lower … and can change dynamically".
  - `maximumReferenceExtendedDynamicRangeColorComponentValue` (10.15).

  — [current](https://developer.apple.com/documentation/appkit/nsscreen/maximumextendeddynamicrangecolorcomponentvalue), [potential](https://developer.apple.com/documentation/appkit/nsscreen/maximumpotentialextendeddynamicrangecolorcomponentvalue), [reference](https://developer.apple.com/documentation/appkit/nsscreen/maximumreferenceextendeddynamicrangecolorcomponentvalue)
- `CAMetalLayer.wantsExtendedDynamicRangeContent` (10.11) and `CAMetalLayer.edrMetadata` (10.15):
  - You must set `edrMetadata` before `nextDrawable()`.
  - If it is `nil`, there is no tone mapping, and "Values above the maximum … may be clipped".
  - If it is non-nil, the system tone-maps. This requires a float pixel format such as `rgba16Float` and a linear colour space.
  - Tone mapping "requires significant amounts of memory and GPU processing".

  — [wantsExtendedDynamicRangeContent](https://developer.apple.com/documentation/quartzcore/cametallayer/wantsextendeddynamicrangecontent), [edrMetadata](https://developer.apple.com/documentation/quartzcore/cametallayer/edrmetadata)
- `CAEDRMetadata` (10.15) offers `hdr10(minLuminance:maxLuminance:opticalOutputScale:)`, `hdr10(displayInfo:contentInfo:opticalOutputScale:)` and `hlg`. `hlg(ambientViewingEnvironment:)` was added in macOS 14.0 and `isAvailable` in 13.0 — [CAEDRMetadata](https://developer.apple.com/documentation/quartzcore/caedrmetadata)
- New in macOS 26: `CALayer.preferredDynamicRange` (type `CALayer.DynamicRange`) and `CALayer.contentsHeadroom` (`CGFloat`). `CALayer.wantsExtendedDynamicRangeContent` (macOS 14) is **deprecated in 26** ("Use preferredDynamicRange instead") — [preferredDynamicRange](https://developer.apple.com/documentation/quartzcore/calayer/preferreddynamicrange), [contentsHeadroom](https://developer.apple.com/documentation/quartzcore/calayer/contentsheadroom), [CALayer.wantsExtendedDynamicRangeContent](https://developer.apple.com/documentation/quartzcore/calayer/wantsextendeddynamicrangecontent)

### Inferences
- **Feeding Dolby Vision from MKV** (prototype plan):
  1. FFmpeg's Matroska demuxer exposes the DV configuration record (from `BlockAdditionMapping`) as `AV_PKT_DATA_DOVI_CONF` side data. This is from FFmpeg API knowledge and wasn't re-verified in this pass.
  2. Serialise it as a `dvcC` box (profiles 7 and below) or a `dvvC` box (profiles 8–10).
  3. Put that box together with `hvcC` into `SampleDescriptionExtensionAtoms`.
  4. Use codec type `dvh1` (`kCMVideoCodecType_DolbyVisionHEVC`) for Profile 5.
  5. For 8.1/8.4, test both `dvh1`+`dvvC` and `hvc1`+`dvvC`. The HLS model treats 8.x as `hvc1` plus a supplemental `dvh1`.
  6. Pass access units through untouched so the RPU NAL units stay inline.
  7. Don't decode Dolby Vision yourself if you want DV mapping.
- **Profile 7** (UHD Blu-ray remuxes): in the Rust demuxer, drop the enhancement layer and convert the RPU to 8.1 with libdovi on the fly. FEL titles lose their enhancement-layer detail; MEL titles lose almost nothing.
- **Profile 5 (IPT-PQ-c2)** has no HDR10 fallback. FFmpeg's VideoToolbox hwaccel ignores DV config, and a Metal path would show wrong colours unless you implement DV reshaping. Route Profile 5 only through compressed passthrough to `AVSampleBufferDisplayLayer`.
- **HDR10+ in MKV.**
  - Compressed path: the HEVC SEI travels in-band, and the decoder may handle it (unverified).
  - Decoded path: attach the per-frame data as `kCMSampleAttachmentKey_HDR10PlusPerFrameData` (macOS 13 and later).
- **Metal path** (AI upscaling or custom shaders):
  - Configure `CAMetalLayer` with `rgba16Float`, an extended-linear or PQ colour space and `wantsExtendedDynamicRangeContent`.
  - Set `CAEDRMetadata.hdr10(...)` from the file's MDCV/CLL for system tone mapping.
  - Re-read `NSScreen` headroom when the screen or brightness changes.
  - On macOS 26 and later, prefer `preferredDynamicRange` and `contentsHeadroom` for non-Metal layers.
- **Subtitles over HDR.** Render them in an overlay layer at SDR reference white (1.0) so white text doesn't glare at peak brightness. This is a design inference.

### Gaps
- No Apple document lists which Dolby Vision profiles AVFoundation supports for **local-file** playback on macOS. 8.1 and 8.4 are documented only as HLS supplemental codecs.
- Untested:
  - Whether `AVSampleBufferDisplayLayer` engages DV display management for `hvc1`+`dvvC` versus `dvh1` sample buffers.
  - Whether DV Profile 10 (AV1) works on M3 and later Macs.
- No public API was found for DV per-frame metadata from `VTDecompressionSession` output.
- Tone-mapping behaviour and quality on SDR displays and external HDR TVs is uncharacterised. Macs don't output a Dolby Vision "tunnelled" signal; this is believed but unverified.

## 3. VideoToolbox hardware decode support by chip; FFmpeg's videotoolbox hwaccel

### Takeaway
- All Apple-silicon Macs hardware-decode H.264 and HEVC.
- ProRes engines arrive with M1 Pro/Max and M2.
- **AV1 hardware decode starts with M3** and is present on M5.
- **No VVC/H.266 exists anywhere in Core Media.**
- VP9 relies on a supplemental decoder registered at runtime.

Detect capabilities at runtime with `VTIsHardwareDecodeSupported` rather than a hard-coded chip table. FFmpeg's videotoolbox hwaccel covers H.263, H.264, HEVC, MPEG-1/2/4, ProRes and ProRes RAW, with VP9 and AV1 in separate hwaccels. It has no Dolby Vision handling.

### Cited Findings

| Chip | Apple's description of media decode | Source |
|---|---|---|
| M1 (base) | Not fetched in this pass. Apple's M1 Pro/Max release presents ProRes acceleration as new to those chips. | [Newsroom Oct 2021](https://www.apple.com/newsroom/2021/10/introducing-m1-pro-and-m1-max-the-most-powerful-chips-apple-has-ever-built/) |
| M1 Pro / M1 Max | "Apple-designed media engine"; "dedicated acceleration for the ProRes professional video codec"; M1 Max has "two ProRes accelerators" | [Newsroom Oct 2021](https://www.apple.com/newsroom/2021/10/introducing-m1-pro-and-m1-max-the-most-powerful-chips-apple-has-ever-built/) |
| M2 | "higher-bandwidth video decoder, supporting 8K H.264 and HEVC video"; ProRes engine plays "multiple streams of both 4K and 8K video" | [Newsroom Jun 2022](https://www.apple.com/newsroom/2022/06/apple-unveils-m2-with-breakthrough-performance-and-capabilities/) |
| M3 / M3 Pro / M3 Max | Hardware acceleration for "H.264, HEVC, ProRes, and ProRes RAW"; "the media engine supports AV1 decoding, enabling power-efficient playback of streaming services" | [Newsroom Oct 2023](https://www.apple.com/newsroom/2023/10/apple-unveils-m3-m3-pro-and-m3-max-the-most-advanced-chips-for-a-personal-computer/) |
| M4 family | Not fetched (gap) | — |
| M5 Pro / M5 Max (MacBook Pro 14-inch, 2026) | "Hardware-accelerated H.264, HEVC, ProRes, and ProRes RAW"; "Video decode engine"; "AV1 decode". M5 Max has "Two ProRes encode and decode engines". | [Apple Support 126318](https://support.apple.com/en-us/126318) |
| M5 (base) | All M5 variants list AV1 decode (secondary source, seen only in a search snippet) | [Wikipedia: Apple M5](https://en.wikipedia.org/wiki/Apple_M5) |

- **AV1 on M1/M2.** A third-party VideoToolbox bridge says that on M1/M2, VideoToolbox "either takes its internal software AV1 path … or returns a non-zero OSStatus at VTDecompressionSessionCreate" — [oxideav-videotoolbox](https://docs.rs/crate/oxideav-videotoolbox/0.0.3) (secondary). An FFmpeg ticket requesting the AV1 hwaccel cites the M3 family — [FFmpeg ticket #10642](https://trac.ffmpeg.org/ticket/10642)
- **AV1 through `VTDecompressionSession`.** There is no helper like `CMVideoFormatDescriptionCreateFromHEVCParameterSets` for AV1. Developers report:
  - You must put `av1C` in `SampleDescriptionExtensionAtoms`; without it you get -8971.
  - The sequence header OBU must be appended to `av1C`; otherwise you get -12911.
  - The sequence header OBU must also begin the first frame; otherwise the callback returns -12909.
  - 8K AV1 failed with an allocation error on iPhone 15 Pro Max while 4K worked.

  These are developer reports with no Apple reply — [Apple Developer Forums thread 739953](https://developer.apple.com/forums/thread/739953)
- VideoToolbox runtime capability APIs (min macOS):
  - `VTIsHardwareDecodeSupported` (10.13)
  - `kVTVideoDecoderSpecification_RequireHardwareAcceleratedVideoDecoder` (10.9)
  - `VTRegisterSupplementalVideoDecoderIfAvailable` (macOS 11.0; iOS 26.2)
  - `VTRegisterProfessionalVideoWorkflowVideoDecoders` (macOS 10.9, macOS only)

  — [VTIsHardwareDecodeSupported](<https://developer.apple.com/documentation/videotoolbox/vtishardwaredecodesupported(_:)>), [RequireHardwareAcceleratedVideoDecoder](https://developer.apple.com/documentation/videotoolbox/kvtvideodecoderspecification_requirehardwareacceleratedvideodecoder), [VTRegisterSupplementalVideoDecoderIfAvailable](<https://developer.apple.com/documentation/videotoolbox/vtregistersupplementalvideodecoderifavailable(_:)>), [VTRegisterProfessionalVideoWorkflowVideoDecoders](<https://developer.apple.com/documentation/videotoolbox/vtregisterprofessionalvideoworkflowvideodecoders()>)
- **VVC.** No VVC/H.266 codec type exists in Core Media's documented codec list — [Video codec constants](https://developer.apple.com/documentation/coremedia/video-codec-constants)
- **4:2:2 10-bit.**
  - Adobe announced "Hardware Acceleration decode of HEVC/H264 4:2:2 10 bit" on Mac ARM in a 2021 Premiere beta — [Adobe community](https://community.adobe.com/t5/premiere-pro-beta-discussions/discuss-hardware-acceleration-decode-for-4-2-2-10-bit-h264-hevc-now-available-on-mac-arm-beta/td-p/12323477)
  - An FFmpeg user reports 10-bit 4:2:2 **H.264** falls back to software on M1 Pro — [FFmpeg ticket #11216](https://trac.ffmpeg.org/ticket/11216)
- **FFmpeg hwaccels.**
  - `videotoolbox.c` defines hwaccels for h263, h264, hevc, mpeg1, mpeg2, mpeg4, prores and prores_raw — [FFmpeg videotoolbox.c](https://github.com/FFmpeg/FFmpeg/blob/master/libavcodec/videotoolbox.c)
  - `vp9_videotoolbox` is in `videotoolbox_vp9.c` — [FFmpeg videotoolbox_vp9.c](https://github.com/FFmpeg/FFmpeg/blob/master/libavcodec/videotoolbox_vp9.c)
  - `av1_videotoolbox` is in `videotoolbox_av1.c` (copyright 2023 Jan Ekström, 2024 Ruslan Chernenko, 2024 Martin Storsjö) — [FFmpeg videotoolbox_av1.c](https://github.com/FFmpeg/FFmpeg/blob/master/libavcodec/videotoolbox_av1.c)
- **FFmpeg decoder session behaviour** — all from [videotoolbox.c](https://github.com/FFmpeg/FFmpeg/blob/master/libavcodec/videotoolbox.c):
  - It calls `VTRegisterSupplementalVideoDecoderIfAvailable(codec)` for whichever codec starts (macOS 11 guard).
  - It calls `VTRegisterProfessionalVideoWorkflowVideoDecoders` for ProRes.
  - It uses `EnableHardwareAcceleratedVideoDecoder` (software fallback allowed) for HEVC, ProRes and ProRes RAW, and `Require…` for every other codec.
  - Output pixel formats: NV12; P010 (10-bit 4:2:0); NV16/P210 (4:2:2); NV24/P410 (4:4:4); P216/P416 (more than 10 bits); AYUV/AYUV64 (alpha).
  - It builds `avcC`/`hvcC`/`esds` itself, with `vpcC`/`av1C` builders elsewhere, and has **no dvcC/dvvC handling**.
  - It reconfigures the session on decoder errors other than -17694.

### Inferences
- **Decode routing** (try in this order):
  1. Compressed passthrough to `AVSampleBufferDisplayLayer` for H.264, HEVC, DV and ProRes, plus AV1 on M3 and later.
  2. Otherwise, FFmpeg with the videotoolbox hwaccel, which gives `CVPixelBuffer`s.
  3. Otherwise, FFmpeg software decoding. This covers dav1d for AV1 on M1/M2, VP9 if the supplemental decoder is unavailable, and VC-1, MPEG-2, etc.
- Because FFmpeg *requires* hardware for AV1, the av1 hwaccel fails cleanly on M1/M2 and FFmpeg falls back to software. That's the desired behaviour.
- Base M1 likely decodes ProRes without a dedicated engine (unverified). VP9 hardware vs. software on each chip is unknown. Measure `VTIsHardwareDecodeSupported(kCMVideoCodecType_VP9)` after registering the supplemental decoder.

### Gaps
- M1 base, M2 Pro/Max and the M4 family spec pages were not fetched.
- No per-chip data was found for 4:2:2 10-bit HEVC decode.
- Unknown: AV1 film-grain synthesis, 10-bit, 8K and level limits on Mac, and maximum decode level or resolution per chip.

## 4. Audio: codecs, Atmos, spatial audio, HDMI passthrough

### Takeaway
Apple decodes AAC (including USAC/xHE-AAC), ALAC, AC-3, E-AC-3, FLAC, Opus and MP3. Macs list Dolby Atmos playback. **TrueHD, DTS and DTS-HD are not Apple codecs**, so decode them with FFmpeg to PCM.

`AVSampleBufferAudioRenderer` spatialises multichannel content by default (`allowedAudioSpatializationFormats`, macOS 12), which gives spatial audio with AirPods.

Bitstream passthrough on macOS is documented only for AC-3/DTS (IEC 60958) via exclusive "hog" mode. There's no documented E-AC-3, TrueHD or DTS-HD passthrough.

### Cited Findings
- Audio format IDs (min macOS):
  - `kAudioFormatAC3` (10.2)
  - `kAudioFormat60958AC3` (10.2; AC-3 "packaged for transport over an IEC 60958-compliant digital audio interface")
  - `kAudioFormatEnhancedAC3` (10.11)
  - `kAudioFormatFLAC` (10.13)
  - `kAudioFormatOpus` (10.13)
  - `kAudioFormatMPEGD_USAC` (10.15; xHE-AAC)
  - `kAudioFormatAPAC` (10.15)

  — [AC3](https://developer.apple.com/documentation/coreaudiotypes/kaudioformatac3), [60958AC3](https://developer.apple.com/documentation/coreaudiotypes/kaudioformat60958ac3), [EnhancedAC3](https://developer.apple.com/documentation/coreaudiotypes/kaudioformatenhancedac3), [FLAC](https://developer.apple.com/documentation/coreaudiotypes/kaudioformatflac), [Opus](https://developer.apple.com/documentation/coreaudiotypes/kaudioformatopus), [USAC](https://developer.apple.com/documentation/coreaudiotypes/kaudioformatmpegd_usac), [APAC](https://developer.apple.com/documentation/coreaudiotypes/kaudioformatapac)
- Mac spec sheet: audio playback formats "include AAC, MP3, Apple Lossless, FLAC, Dolby Digital, Dolby Digital Plus, and Dolby Atmos". The sheet also says "HDMI port supports multichannel audio output" — [Apple Support 126318](https://support.apple.com/en-us/126318)
- `AVSampleBufferAudioRenderer.allowedAudioSpatializationFormats` (min macOS 12.0):
  - The default, `multichannel`, spatialises "any decodable multichannel layout".
  - `monoStereoAndMultichannel` and `monoAndStereo` are the other options.
  - Content tagged as binaural ignores the setting.
  - The property isn't KVO-observable.

  — [allowedAudioSpatializationFormats](https://developer.apple.com/documentation/avfoundation/avsamplebufferaudiorenderer/allowedaudiospatializationformats)
- `audioOutputDeviceUniqueID` (macOS only, 10.13) routes a renderer to a specific output device — [doc](https://developer.apple.com/documentation/avfoundation/avsamplebufferaudiorenderer/audiooutputdeviceuniqueid)
- `intendedSpatialAudioExperience` exists only on visionOS 26 — [AVSampleBufferRenderSynchronizer](https://developer.apple.com/documentation/avfoundation/avsamplebufferrendersynchronizer)
- On macOS 27 the audio Receiver reports `.outputConfigurationChanged` and `.wasFlushedAutomatically(at:)` as rendering events and suggested-flush reasons — [Audio Receiver RenderingEvent](https://developer.apple.com/documentation/avfoundation/avsamplebufferaudiorenderer/receiver/renderingevent)
- mpv's macOS audio outputs (all from [mpv ao.rst](https://github.com/mpv-player/mpv/blob/master/DOCS/man/ao.rst)):
  - `coreaudio` "Automatically redirects to coreaudio_exclusive when playing compressed formats".
  - `coreaudio_exclusive` uses "direct device access and exclusive mode (bypasses the sound server)".
  - Passthrough is mentioned only for AC3 and DTS.
  - `--coreaudio-change-physical-format` makes "multichannel audio output … actually work" but changes system-wide settings.
  - `--coreaudio-spdif-hack` passes AC3/DTS as PCM.
  - `avfoundation` is built on `AVSampleBufferAudioRenderer` with spatial audio and may hang unless mpv runs from its app bundle.
- lumen-player (third-party, tvOS):
  - It stream-copies AC-3, E-AC-3, AAC, FLAC and ALAC.
  - For Atmos it writes the JOC fields of the `dec3` box and declares `CHANNELS="16/JOC"`.
  - It re-encodes TrueHD and DTS to FLAC up to 24-bit ("the Atmos objects are gone").

  — [lumen-player](https://github.com/kristofferR/lumen-player)

### Inferences
- **Audio routing:**
  - **Passthrough to the audio renderer:** AAC, ALAC, AC-3, E-AC-3 (including JOC), FLAC, Opus and MP3 go compressed into `AVSampleBufferAudioRenderer`, so Apple handles Atmos objects and spatialisation.
  - **FFmpeg decode to PCM:** TrueHD (Atmos becomes a 7.1 bed), DTS, DTS-HD MA, DTS:X and Vorbis are decoded to Float32 LPCM with a correct `AudioChannelLayout` tag such as 7.1 or 5.1(side), so the spatialiser places channels correctly.
- **Atmos path.** E-AC-3 JOC into `AVSampleBufferAudioRenderer` is the most promising route to object-based Atmos and head-tracked spatial audio on a Mac. This is unverified for this renderer specifically; prototype it.
- **HDMI passthrough.** Treat it as an optional "exclusive digital output" mode that sets Core Audio hog mode with `kAudioFormat60958AC3`, for AC-3/DTS only. Default to decoded multichannel LPCM over HDMI.
- **App bundle.** Ship as a proper app bundle. mpv's warning suggests spatial audio depends on bundle context.

### Gaps
- There is no documented list of compressed formats that `AVSampleBufferAudioRenderer` accepts (for example Opus, FLAC or E-AC-3 JOC).
- Unconfirmed:
  - Whether Atmos objects are rendered when E-AC-3 JOC goes through this renderer on macOS.
  - The head-tracking requirements for third-party apps.
  - Whether E-AC-3, TrueHD or DTS-HD bitstreams can pass through HDMI on macOS.

## 5. Picture in Picture, Now Playing (including the macOS 27 Now Playing framework), display sleep and frame pacing

### Takeaway
- **Picture in Picture:** use `AVPictureInPictureController.ContentSource(sampleBufferDisplayLayer:playbackDelegate:)` (macOS 12).
- **Now Playing:** on macOS 26 use `MPNowPlayingInfoCenter` and `MPRemoteCommandCenter`. macOS 27 adds the Swift **Now Playing** framework (`MediaSession` with an Observable model), and Apple says not to mix the two.
- **Display sleep:** the sample-buffer layer has its own `preventsDisplaySleepDuringVideoPlayback`.
- **Frame pacing:** use `CADisplayLink`/`CAMetalDisplayLink` (macOS 14).
- **Refresh-rate switching:** there is no public refresh-rate-matching API on macOS. `AVDisplayCriteria` and `AVDisplayManager` are tvOS/visionOS only.

### Cited Findings
- **Picture in Picture APIs.** `AVPictureInPictureController` requires macOS 10.15. `ContentSource` with `init(sampleBufferDisplayLayer:playbackDelegate:)` requires macOS 12.0. `AVPictureInPictureSampleBufferPlaybackDelegate` (macOS 12.0) requires these methods:
  - `pictureInPictureController(_:setPlaying:)`
  - `pictureInPictureControllerTimeRangeForPlayback(_:)`
  - `pictureInPictureControllerIsPlaybackPaused(_:)`
  - `pictureInPictureController(_:didTransitionToRenderSize:)`
  - `pictureInPictureController(_:skipByInterval:completion:)`
  - `pictureInPictureControllerShouldProhibitBackgroundAudioPlayback(_:)`

  — [AVPictureInPictureController](https://developer.apple.com/documentation/avkit/avpictureinpicturecontroller), [ContentSource](https://developer.apple.com/documentation/avkit/avpictureinpicturecontroller/contentsource-swift.class), [delegate](https://developer.apple.com/documentation/avkit/avpictureinpicturesamplebufferplaybackdelegate)
- **Picture in Picture guidance** (from [Adopting Picture in Picture in a Custom Player](https://developer.apple.com/documentation/avkit/adopting-picture-in-picture-in-a-custom-player)):
  - Check `isPictureInPictureSupported()`.
  - "maintain a strong reference to the controller".
  - Observe `isPictureInPicturePossible`.
  - Use the system start/stop button images.
  - "The system supports displaying content from an AVPlayerLayer or AVSampleBufferDisplayLayer in a PiP window".
- In lumen-player, subtitles drawn as a SwiftUI overlay "stay in the app window and don't follow the PiP layer" — [lumen-player](https://github.com/kristofferR/lumen-player)
- **Legacy Now Playing:** `MPNowPlayingInfoCenter` and `MPRemoteCommandCenter` require macOS 10.12.2 — [MPNowPlayingInfoCenter](https://developer.apple.com/documentation/mediaplayer/mpnowplayinginfocenter), [MPRemoteCommandCenter](https://developer.apple.com/documentation/mediaplayer/mpremotecommandcenter)
- **Now Playing framework (macOS 27).**
  - `MediaSession`, `MediaSessionRepresentable`, `MediaPlaybackSnapshot` and `MediaSessionError` are available on macOS 27.0.
  - `RemoteMediaSession*` and `MediaDevice` are listed for iOS and Mac Catalyst 27 only, not macOS.
  - Apple's documentation says: "Don't mix the Now Playing framework with the MPNowPlayingInfoCenter and MPRemoteCommandCenter APIs from the MediaPlayer framework for local playback. Doing so results in undefined behavior."

  — [Now Playing](https://developer.apple.com/documentation/nowplaying), [MediaSession](https://developer.apple.com/documentation/nowplaying/mediasession)
- **How a Now Playing session works** (WWDC26 session 312, [Meet the Now Playing framework](https://developer.apple.com/videos/play/wwdc2026/312/)):
  - The app adopts `MediaSessionRepresentable` on an `@Observable` model and passes it to `MediaSession(model)`, which keeps system surfaces updated as the model changes.
  - The model provides `content`: `GenericContent`, `Music`, `Podcast` or `MovieContent`, with an `Artwork` that uses an async closure called at the size the system needs.
  - It provides a `playbackSnapshot`: `MediaPlaybackSnapshot(state: .playing()/.paused)`, including `elapsedTime` for finite content.
  - It provides `commands`: `.play`, `.pause`, `.previous` and `.next` closures.
- **Display sleep** (min macOS):
  - `AVSampleBufferDisplayLayer.preventsDisplaySleepDuringVideoPlayback` (10.15)
  - `AVPlayer.preventsDisplaySleepDuringVideoPlayback` (10.14)
  - `ProcessInfo.ActivityOptions.idleDisplaySleepDisabled` (10.9)
  - `kIOPMAssertionTypePreventUserIdleDisplaySleep` (10.7)

  — [layer](https://developer.apple.com/documentation/avfoundation/avsamplebufferdisplaylayer/preventsdisplaysleepduringvideoplayback), [AVPlayer](https://developer.apple.com/documentation/avfoundation/avplayer/preventsdisplaysleepduringvideoplayback), [ProcessInfo](https://developer.apple.com/documentation/foundation/processinfo/activityoptions/idledisplaysleepdisabled), [IOKit](https://developer.apple.com/documentation/iokit/kiopmassertiontypepreventuseridledisplaysleep)
- **Display links (macOS 14).**
  - `CADisplayLink` is available via `NSView`/`NSWindow`/`NSScreen.displayLink(target:selector:)`.
  - `CADisplayLink.preferredFrameRateRange` requires macOS 14; `CAFrameRateRange` requires macOS 12.
  - `CAMetalDisplayLink` requires macOS 14. Apple says to use it "If your app needs more control over refresh rate".
  - "actual frame rates are always a factor of the maximum refresh rate". Use `targetTimestamp - timestamp` for the actual frame duration.

  — [CADisplayLink](https://developer.apple.com/documentation/quartzcore/cadisplaylink), [NSView.displayLink](<https://developer.apple.com/documentation/appkit/nsview/displaylink(target:selector:)>), [preferredFrameRateRange](https://developer.apple.com/documentation/quartzcore/cadisplaylink/preferredframeraterange), [CAMetalDisplayLink](https://developer.apple.com/documentation/quartzcore/cametaldisplaylink)
- `NSScreen.maximumFramesPerSecond` and `minimumRefreshInterval` require macOS 12 — [maximumFramesPerSecond](https://developer.apple.com/documentation/appkit/nsscreen/maximumframespersecond), [minimumRefreshInterval](https://developer.apple.com/documentation/appkit/nsscreen/minimumrefreshinterval)
- **Variable refresh rate** (WWDC21 session 10147, [Optimize for variable refresh rate displays](https://developer.apple.com/videos/play/wwdc2021/10147/)):
  - On macOS, Adaptive-Sync scheduling requires a VRR-capable screen (minimum and maximum refresh intervals differ) **and a full-screen window**.
  - Present at the highest rate you can sustain evenly.
  - Use `presentDrawable:afterMinimumDuration:` or `presentDrawable:atTime:`.
- `AVDisplayManager` and `AVDisplayCriteria` (content-rate and dynamic-range matching) are listed only for tvOS 11.2 and later and visionOS — [AVDisplayManager](https://developer.apple.com/documentation/avkit/avdisplaymanager), [AVDisplayCriteria](https://developer.apple.com/documentation/avfoundation/avdisplaycriteria)

### Inferences
- **Subtitles in Picture in Picture.** Subtitles drawn in a separate layer won't appear in PiP. Either composite subtitles into the frames while PiP is active (the Metal path, or burning them into pixel buffers) or accept that PiP shows no subtitles.
- **Now Playing.** Use the MediaPlayer APIs on macOS 26 and switch wholesale to `MediaSession` on macOS 27 or later, behind `if #available`.
- **Frame pacing.**
  - With the sample-buffer layer, presentation timing follows the synchronizer timebase. The app can't pick refresh rates.
  - Whether the layer drives ProMotion panels to a content-multiple rate (for example 48 or 120 Hz for 24p) is undocumented. Measure it with `totalAccumulatedFrameDelay` and judder tests.
  - On a fixed 60 Hz external display, 24p shows 3:2 judder unless you change the display mode through Core Graphics display-mode APIs, which weren't researched here. Make that an optional full-screen "match frame rate" feature.

### Gaps
- No documentation covers how the sample-buffer layer adapts refresh rate on ProMotion or Adaptive-Sync.
- macOS-specific Picture in Picture gotchas, such as HDR in PiP and subtitle behaviour, are undocumented.
- Not confirmed: whether the macOS Control Center and menu-bar Now Playing UI reads the new framework on 27, and the details of `MovieContent` fields.

## 6. On-device ML/AI: VTFrameProcessor, SpeechAnalyzer, Translation (plus Vision, Sound Analysis, Music Understanding, and macOS 27 generated subtitles)

### Takeaway
- **Video effects.** `VTFrameProcessor` (macOS 15.4) gives Apple-silicon ML video effects. Frame-rate conversion, motion blur and optical flow arrived in 15.4. Super-resolution, temporal noise filter and low-latency super-resolution/interpolation arrived in macOS 26. The low-latency effects are aimed at video calls and have tight input-size limits, about 720p for super-resolution. The quality super-resolution model needs a download. That makes real-time 1080p→4K upscaling of movies a poor fit; frame interpolation at 1080p or below is plausible on stronger chips.
- **Speech.** `SpeechAnalyzer`/`SpeechTranscriber` (macOS 26) is fast, on-device and sample-accurately timestamped, which suits generating subtitles.
- **Translation.** `TranslationSession` gained a non-UI initializer in macOS 26 and an Apple Intelligence "high fidelity" strategy in 26.4.
- **Generated subtitles.** macOS 27 adds system-generated subtitles, but Apple presents them through `AVPlayer`-family UI, so a custom engine must build its own.
- **Music Understanding** (macOS 27) can help with intro/credits detection, but it is music-oriented.

### Cited Findings
**VTFrameProcessor (VideoToolbox)**
- `VTFrameProcessor` (min macOS 15.4; iOS 26) provides `startSession(configuration:)`, `process(parameters:completionHandler:)`, `process(with:parameters:)` (Metal), `processWithParameters:frameOutputHandler:` and `endSession()` (all 15.4). The Swift async `process(parameters:)` requires macOS 26.0 — [VTFrameProcessor](https://developer.apple.com/documentation/videotoolbox/vtframeprocessor)
- Configuration availability:
  - macOS 15.4, iOS 26, no tvOS/visionOS: `VTFrameRateConversionConfiguration`, `VTMotionBlurConfiguration`, `VTOpticalFlowConfiguration`.
  - macOS 26: `VTSuperResolutionScalerConfiguration` and `VTTemporalNoiseFilterConfiguration`.
  - macOS 26, also tvOS and visionOS 26: `VTLowLatencySuperResolutionScalerConfiguration` and `VTLowLatencyFrameInterpolationConfiguration`.

  — [FRC](https://developer.apple.com/documentation/videotoolbox/vtframerateconversionconfiguration), [motion blur](https://developer.apple.com/documentation/videotoolbox/vtmotionblurconfiguration), [optical flow](https://developer.apple.com/documentation/videotoolbox/vtopticalflowconfiguration), [super resolution](https://developer.apple.com/documentation/videotoolbox/vtsuperresolutionscalerconfiguration), [temporal noise](https://developer.apple.com/documentation/videotoolbox/vttemporalnoisefilterconfiguration), [LL super resolution](https://developer.apple.com/documentation/videotoolbox/vtlowlatencysuperresolutionscalerconfiguration), [LL interpolation](https://developer.apple.com/documentation/videotoolbox/vtlowlatencyframeinterpolationconfiguration)
- **Super-resolution scaler.** It "may require ML models which the framework needs to download". Check `configurationModelStatus`, trigger `downloadConfigurationModel(completionHandler:)` and track `configurationModelPercentageAvailable`. Apple says to "drive download with user awareness and interaction". It also exposes `supportedScaleFactors`, `qualityPrioritization`, `revision`, `inputType` and `isSupported` — [VTSuperResolutionScalerConfiguration](https://developer.apple.com/documentation/videotoolbox/vtsuperresolutionscalerconfiguration)
- **Low-latency frame interpolation.**
  - It does "either purely temporal interpolation … or temporal and spatial interpolation".
  - In the combined mode it "can only perform 2x upscaling, and a single frame of temporal interpolation".
  - It requires a previous frame and a source frame.
  - At `startSession`, "ML model loading may take longer than a frame time".
  - macOS 27 adds `maximumDimension(forSpatialScaleFactor:)` and `maximumPixelCount(forSpatialScaleFactor:)` to both low-latency classes, and `supportedScaleFactors` to low-latency super-resolution. Low-latency super-resolution also has `minimumDimensions` and `maximumDimensions` (26).

  — [LL interpolation](https://developer.apple.com/documentation/videotoolbox/vtlowlatencyframeinterpolationconfiguration), [LL super resolution](https://developer.apple.com/documentation/videotoolbox/vtlowlatencysuperresolutionscalerconfiguration)
- **Temporal noise filter.** It has `isSupported`, minimum and maximum dimensions, and `previousFrameCount`/`nextFrameCount` reference-frame counts — [VTTemporalNoiseFilterConfiguration](https://developer.apple.com/documentation/videotoolbox/vttemporalnoisefilterconfiguration)
- **WWDC25 session 300** ([Enhance your app with machine-learning-based video effects](https://developer.apple.com/videos/play/wwdc2025/300/)):
  - FRC, super-resolution and motion blur target editing.
  - Low-latency interpolation and super-resolution target real-time use such as video conferencing, enhanced "on the receiving device".
  - The effects are "optimized for Apple silicon".
  - Optical flow is expensive and can be precomputed.
  - The session gives no benchmarks and no chip requirements.
- **Third-party measurements (unverified).**
  - FrameInterp 1.4, on M4 with macOS 26.7 ([release notes](https://github.com/lrylnx/frameinterp/releases/tag/v1.4)):
    - Low-latency super-resolution is "capped by the 921,600-pixel budget (max 960×960 source)", which equals 1280×720. It shares that budget with interpolation.
    - `VTSuperResolutionScaler` is "4× only", and its model "must be downloaded".
    - The temporal noise filter's "output is byte-identical to the input (silent passthrough)".
    - The app states a requirement of "macOS 26.0+ / Apple Silicon (M1 or later)".
  - 60FPSVideo, on M2 Max with macOS 27.0.1 ([60FPSVideo](https://github.com/wasim-osman/60FPSVideo)):
    - The low-latency path "silently fails above 1920×1080 while `startSession` still reports success", with -19730 at 2048×1080 and above.
    - It runs at 7.99 ms per operation at 720p and 22.24 ms at 1080p.
    - `frameSupportedPixelFormats` "misreports which formats actually work".
    - "the Swift `async` `process()` silently does no work".
    - `SubmissionMode` must match reality.
    - P010 HDR stays intact end to end.

**Speech (subtitle generation)**
- `SpeechAnalyzer`, `SpeechTranscriber`, `SpeechDetector` (voice activity detection) and `AssetInventory` require macOS 26.0 (and iOS, tvOS and visionOS 26). `DictationTranscriber` requires macOS 26.0 and isn't on tvOS — [SpeechAnalyzer](https://developer.apple.com/documentation/speech/speechanalyzer), [SpeechTranscriber](https://developer.apple.com/documentation/speech/speechtranscriber), [DictationTranscriber](https://developer.apple.com/documentation/speech/dictationtranscriber), [SpeechDetector](https://developer.apple.com/documentation/speech/speechdetector)
- `SpeechTranscriber` provides `isAvailable` (a device-capability check), `supportedLocales` (including downloadable ones), `installedLocales` and `supportedLocale(equivalentTo:)`. If the device isn't supported, Apple suggests `DictationTranscriber` — [SpeechTranscriber](https://developer.apple.com/documentation/speech/speechtranscriber)
- `AssetInventory`:
  - Models are "downloaded from Apple's servers and managed by the system", shared between apps and kept between launches.
  - Apps get "a certain number of locale-specific asset reservations".
  - Use `assetInstallationRequest(supporting:)` then `downloadAndInstall()`, and `release(reservedLocale:)` to free a slot.

  — [AssetInventory](https://developer.apple.com/documentation/speech/assetinventory)
- **WWDC25 session 277** ([Bring advanced speech-to-text to your app with SpeechAnalyzer](https://developer.apple.com/videos/play/wwdc2025/277/)):
  - The model runs outside the app's memory and doesn't add to app size.
  - It's built for long-form and distant audio.
  - `attributeOptions: [.audioTimeRange]` gives a `CMTimeRange` per text run, "precise to the individual audio sample".
  - Results can be volatile or final.
  - Presets include `.offlineTranscription` and `.progressiveLiveTranscription`.
  - Use `SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith:)`, `analyzeSequence(from:)` for files and `finalizeAndFinish(through:)`.
  - Apple mentions only "certain hardware requirements".
- **Speed (single test, hardware unspecified).** On a 34-minute 4K video, SpeechTranscriber (via the Yap tool) took 0:45, compared with 1:41 for MacWhisper Large V3 Turbo, about 2.2× faster. The tester saw "no noticeable difference in transcription quality" — [MacStories](https://www.macstories.net/stories/hands-on-how-apples-new-speech-apis-outpace-whisper-for-lightning-fast-transcription/)

**macOS 27 system "generated subtitles"**
- **WWDC26 session 256** ([Discover generated subtitles and subtitle styles](https://developer.apple.com/videos/play/wwdc2026/256/)):
  - The system can generate English subtitles on-device from English audio (iOS and macOS 27, also tvOS and visionOS 27).
  - It can translate existing subtitles into other languages (iOS and macOS).
  - No code is required. It works for HLS and file-based playback.
  - Supported devices and languages are in a table that isn't in the transcript.
  - The APIs named are `AVPlayerView`, `AVPlayerLayer`, `AVCaptionRenderer` and `AVLegibleMediaOptionsMenuController`.
- Supporting APIs:
  - `AVLegibleMediaOptionsMenuController` (macOS 26.4)
  - `AVPlayerLayer.setCaptionPreviewProfileID(_:position:text:)` (macOS 26.4), with MediaAccessibility `MACaptionAppearanceCopyProfileIDs`/`SetActiveProfileID`
  - `AVCaptionRenderer` (macOS 12.0)

  — [AVLegibleMediaOptionsMenuController](https://developer.apple.com/documentation/avkit/avlegiblemediaoptionsmenucontroller), [setCaptionPreviewProfileID](<https://developer.apple.com/documentation/avfoundation/avplayerlayer/setcaptionpreviewprofileid(_:position:text:)>), [AVCaptionRenderer](https://developer.apple.com/documentation/avfoundation/avcaptionrenderer)

**Translation**
- `TranslationSession` timeline (min macOS):
  - macOS 15.0: `translate(_:)`, `translate(batch:)`, `translations(from:)`, `prepareTranslation()` and `LanguageAvailability`.
  - macOS 26.0: `init(installedSource:target:)`, which "Creates a translation session to translate between a given source and target language already installed on device", plus `isReady`, `canRequestDownloads` and `cancel()`.
  - macOS 26.4: `Strategy`, where `.highFidelity` is "more fluent translations using Apple Intelligence" and `.lowLatency` is "fast translations using traditional models". Also `init(installedSource:target:preferredStrategy:)` and a formatted-string `translate(_:)` that preserves formatting.

  — [TranslationSession](https://developer.apple.com/documentation/translation/translationsession), [Strategy](https://developer.apple.com/documentation/translation/translationsession/strategy), [LanguageAvailability](https://developer.apple.com/documentation/translation/languageavailability)
- **WWDC24 session 10117** ([Meet the Translation API](https://developer.apple.com/videos/play/wwdc2024/10117/)):
  - Models run on-device and are shared with the Translate app; the languages are the same as Translate's.
  - Query `LanguageAvailability.supportedLanguages` at runtime.
  - Language downloads require user permission.
  - Sessions from `.translationTask` are tied to a view.
  - A `nil` source language auto-detects.
  - Don't mix languages in one batch.
  - It doesn't work in the Simulator.

**Vision, Sound Analysis, Music Understanding**
- Text recognition: `RecognizeTextRequest` (Swift API, macOS 15.0) and `VNRecognizeTextRequest` (macOS 10.15) — [RecognizeTextRequest](https://developer.apple.com/documentation/vision/recognizetextrequest), [VNRecognizeTextRequest](https://developer.apple.com/documentation/vision/vnrecognizetextrequest). WWDC26's "What's new in image understanding" mentions a Vision OCR tool for Foundation Models that reads "over 30 languages". It has nothing video- or credits-specific — [WWDC26 237](https://developer.apple.com/videos/play/wwdc2026/237/)
- Sound classification: `SNClassifySoundRequest` (macOS 10.15) and the built-in classifier `SNClassifierIdentifier.version1` (macOS 12.0) — [SNClassifySoundRequest](https://developer.apple.com/documentation/soundanalysis/snclassifysoundrequest), [version1](https://developer.apple.com/documentation/soundanalysis/snclassifieridentifier/version1)
- **Music Understanding** (min macOS 27.0; all platforms 27):
  - Create a `MusicUnderstandingSession(asset:)` or pass an `audioProvider` (an `AsyncSequence` of `AVReadOnlyAudioPCMBuffer`).
  - Call `analyze()` or `analyze(for:)`.
  - It returns six result types:
    - key
    - rhythm: beats, bars and BPM
    - structure: sections, segments and phrases as `CMTimeRange`s, with **no labels** in `StructureResult`
    - pace
    - instrument activity, for example drums, bass and vocals
    - loudness: LUFS integrated, momentary (400 ms window) and short-term (3 s window), reported every 100 ms, plus peak
  - Everything runs on-device and offline, and results are `Codable`. Final Cut Pro uses it.
  - It's framed entirely around music.

  — [Music Understanding](https://developer.apple.com/documentation/musicunderstanding), [WWDC26 253](https://developer.apple.com/videos/play/wwdc2026/253/)

### Inferences
- **AI subtitles.**
  1. In a background job, decode the dialogue-heavy audio track to PCM in the format `bestAvailableAudioFormat` reports.
  2. Feed it through `analyzeSequence` (`.offlineTranscription` with `.audioTimeRange`).
  3. Build SRT/WebVTT cues from the final results.
  4. Do your own line breaking and cue timing, for example at most 42 characters and 2 lines per cue.
  5. Use `SpeechDetector` to skip music and silence.
  6. Fall back to `DictationTranscriber` where `SpeechTranscriber.isAvailable` is false.
- **Apple's generated subtitles.** These likely apply only to `AVPlayer`-based playback; the session names only AVPlayer-family APIs. A sample-buffer engine shouldn't count on them.
- **Subtitle translation.**
  - Get one-time download consent through `.translationTask` or `prepareTranslation()`.
  - Then, on macOS 26 and later, use `init(installedSource:target:)` from non-UI code.
  - Translate each subtitle file as one batch.
  - Offer `.highFidelity` on 26.4 and later where Apple Intelligence is available.
- **AI upscaling.** Apple's low-latency super-resolution handles only inputs up to about 720p, and the quality scaler is a 4×-only offline model gated behind a download. For 1080p→4K in real time, use MetalFX or a custom Core ML or Metal model (not researched here). `VTFrameProcessor` frame interpolation (24→48/60) at 1080p or below is a candidate "smooth motion" option on stronger chips.
- **Skip Intro/Credits.** Combine several signals:
  - your own cross-episode audio fingerprinting (the strongest signal for intros)
  - Music Understanding section boundaries plus vocal activity and loudness (macOS 27 only)
  - Sound Analysis music/speech classes (macOS 12 and later)
  - Vision OCR text density plus black-frame and silence detection for credits

### Gaps
- No `SpeechTranscriber` locale list, word-error-rate data or hardware gating details. The list is only available at runtime.
- The Translation language list wasn't retrieved (query it at runtime).
- No M1 performance data for `VTFrameProcessor`, and no size for the super-resolution model.
- Not confirmed: whether macOS 27 generated subtitles can work with `AVSampleBufferDisplayLayer`, and how Music Understanding performs on mixed film audio.

## 7. App Sandbox, security-scoped access, sidecar subtitles, XPC isolation, hardened runtime, Quick Look extensions

### Takeaway
- **Library access:** a sandboxed player needs security-scoped bookmarks for library folders, including on external drives.
- **Sidecar subtitles:** use `NSFilePresenter.primaryPresentedItemURL`, whose documentation uses the subtitle case as its example.
- **Isolation:** optionally an XPC service (Swift `XPCListener`/`XPCSession`) to isolate FFmpeg parsing of untrusted files.
- **Hardened runtime:** keep entitlements minimal; FFmpeg doesn't need JIT.
- **Quick Look:** Quick Look preview and thumbnail extensions for MKV must use your own decoder.

### Cited Findings
- **Sandbox file access** ([Accessing files from the macOS App Sandbox](https://developer.apple.com/documentation/security/accessing-files-from-the-macos-app-sandbox)):
  - Users grant access through open/save panels or SwiftUI `fileImporter`, with the "User Selected File" Read Only or Read/Write capability.
  - The container lives in `~/Library/Containers`.
  - In macOS 14 and later, the system links the container to the app's code signature and asks the user when another app tries to enter it. Different signing between App Store and Xcode builds can trigger this prompt.
- `com.apple.security.files.user-selected.read-only` (macOS 10.7) — [doc](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.files.user-selected.read-only)
- **Security-scoped bookmarks.** `URL.BookmarkCreationOptions.withSecurityScope` (10.7): "upon resolution, it provides a security-scoped URL allowing read/write access". Call `startAccessingSecurityScopedResource()` (10.7) before use — [withSecurityScope](https://developer.apple.com/documentation/foundation/nsurl/bookmarkcreationoptions/withsecurityscope), [startAccessingSecurityScopedResource](<https://developer.apple.com/documentation/foundation/nsurl/startaccessingsecurityscopedresource()>)
- **Sidecar subtitles.** `NSFilePresenter.primaryPresentedItemURL` (macOS 10.8): "a subtitle file, by convention, has the same name as its corresponding movie file … If a movie player is sandboxed, an NSOpenPanel object will grant access only to the user-selected movie file … To gain access to a secondary item, first register an NSFilePresenter object for it … [it] must be able to return an NSURL object to its primary item" — [primaryPresentedItemURL](https://developer.apple.com/documentation/foundation/nsfilepresenter/primarypresenteditemurl)
- `CFBundleDocumentTypes` documents `LSItemContentTypes`, `CFBundleTypeRole`, `LSHandlerRank` and other keys. `NSIsRelatedItemType` was not among the child keys returned in this fetch — [CFBundleDocumentTypes](https://developer.apple.com/documentation/bundleresources/information-property-list/cfbundledocumenttypes)
- **Hardened runtime entitlements:**
  - `com.apple.security.cs.disable-library-validation` lets the app load "arbitrary plug-ins or frameworks, without requiring code signing".
  - `com.apple.security.cs.allow-jit` allows `MAP_JIT` memory.

  — [disable-library-validation](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.cs.disable-library-validation), [allow-jit](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.cs.allow-jit)
- **XPC services** ([Creating XPC services](https://developer.apple.com/documentation/xpc/creating-xpc-services)):
  - Create an Xcode "XPC Service" target. launchd starts it on demand.
  - The service runs `XPCListener(service:)`, accepts or rejects each `IncomingSessionRequest`, and exchanges `Codable` messages.
  - The service name is its bundle identifier.
- **Quick Look previews** ([Quick Look](https://developer.apple.com/documentation/quicklook), [QLPreviewingController](https://developer.apple.com/documentation/quicklookui/qlpreviewingcontroller), [QLPreviewProvider](https://developer.apple.com/documentation/quicklook/qlpreviewprovider)):
  - A preview extension uses either a view controller (`QLPreviewingController`; the docs JSON lists macOS 12.0) or a data-based `QLPreviewProvider` that returns a `QLPreviewReply`.
  - Declare types in `QLSupportedContentTypes`.
  - "In macOS, the same types are part of Quick Look UI, so import QuickLookUI".
  - Quick Look natively previews common "Audio and video files".
- **Quick Look thumbnails.** `QLThumbnailProvider` requires macOS 10.15. You implement `provideThumbnail(for:_:)` returning a `QLThumbnailReply`, and Finder shows rich thumbnails once the app is installed — [QLThumbnailProvider](https://developer.apple.com/documentation/quicklookthumbnailing/qlthumbnailprovider), [Providing thumbnails of your custom file types](https://developer.apple.com/documentation/quicklookthumbnailing/providing-thumbnails-of-your-custom-file-types)

### Inferences
- **Library folders on external drives.**
  1. The user picks a folder.
  2. Store a `.withSecurityScope` bookmark. This also needs the app-scope bookmark entitlement; its docs page wasn't found in this pass.
  3. On launch, resolve the bookmark, refresh it if stale and call `startAccessing…`.
  4. Handle unmounted or renamed volumes by asking the user to re-grant access.

  Folder grants also cover sidecar files inside the folder.
- **Sidecar subtitles for single files opened from Finder.** Declare subtitle document types (srt/ass/ssa/vtt/sup/sub+idx) with `NSIsRelatedItemType` = YES, which is standard practice but whose doc page wasn't fetched here. Then use an `NSFilePresenter` per sidecar file with `primaryPresentedItemURL` set to the movie.
- **Isolating untrusted-file parsing.** Run FFmpeg demuxing (and optionally software decoding) in a sandboxed XPC service.
  - Pass in a file handle or bookmark.
  - Return packets or IOSurface-backed frames. That IOSurface objects can travel over XPC wasn't verified in this pass.
  - Keep `AVSampleBufferDisplayLayer` and VideoToolbox in the app.
  - The trade-offs are latency, a copy per frame and complexity. A first version can run in-process with fuzzing instead.
- **Hardened runtime.** Avoid `disable-library-validation` by statically linking or team-signing every dylib. JIT isn't needed, and dav1d/FFmpeg assembly is fine.
- **Quick Look for MKV.** AVFoundation can't open MKV, so both extensions must embed the Rust/FFmpeg decoder. Keep thumbnail generation fast and memory-bounded, and declare or import a Matroska UTI.

### Gaps
- The `NSIsRelatedItemType` and app-scope bookmark entitlement pages weren't retrieved (the latter returned 404).
- Unknown: whether macOS declares a system UTI for MKV, and whether Quick Look extensions can use hardware decoding.
- The removal of legacy `.qlgenerator` plug-ins wasn't verified.
- Unknown: the rules for XPC-service sandbox inheritance (`com.apple.security.inherit` returned 404 in the docs JSON).

## 8. Liquid Glass for player controls (macOS 26/27)

### Takeaway
- **macOS 26:** build the HUD with SwiftUI `glassEffect(_:in:)` and `Glass.clear`/`.regular`, grouped in a `GlassEffectContainer`, or with AppKit's `NSGlassEffectView` and `NSGlassEffectContainerView`.
- **macOS 27:** adds interactive glass for AppKit (`NSGlassEffectView.effectIsInteractive`), plus concentric-corner and event-pass-through guidance.

### Cited Findings
- **SwiftUI** (all macOS 26.0): `glassEffect(_:in:)`; `Glass` with `.regular`, `.clear` ("The clear variant of glass"), `.identity`, `tint(_:)` and `interactive(_:)`; and `GlassEffectContainer` — [glassEffect](<https://developer.apple.com/documentation/swiftui/view/glasseffect(_:in:)>), [Glass](https://developer.apple.com/documentation/swiftui/glass), [GlassEffectContainer](https://developer.apple.com/documentation/swiftui/glasseffectcontainer)
- **AppKit.**
  - `NSGlassEffectView` (macOS 26) has `contentView`, `cornerRadius`, `style` and `tintColor`.
  - `effectIsInteractive` (**macOS 27.0**) "adds a visual response to user interactions".
  - `NSGlassEffectContainerView` (macOS 26) merges nearby glass views.

  — [NSGlassEffectView](https://developer.apple.com/documentation/appkit/nsglasseffectview), [NSGlassEffectContainerView](https://developer.apple.com/documentation/appkit/nsglasseffectcontainerview)
- **macOS 27 design changes** ([WWDC26 289: Modernize your AppKit app](https://developer.apple.com/videos/play/wwdc2026/289/)):
  - The scroll-edge effect becomes hard-edged when there's free-floating title text.
  - Sidebars extend to the window edges.
  - Bordered toolbar items over the sidebar adopt glass.
  - A new interactive glass "bounce" is meant for controls, not all glass.
  - Concentric corners come from `NSViewCornerConfiguration` with `.containerConcentric`.
  - Overlapping sibling views can swallow mouse events. Override `hitTest` to return `nil` on pass-through overlays.

### Inferences
- **HUD material.** Use `.clear` glass, which is more transparent, for a transport bar over video. Group the buttons in one container.
- **Interaction.** On macOS 27, enable interactive glass for the buttons.
- **Pass-through.** Make the subtitle and HUD overlay layers pass through clicks.
- **Power.** Auto-hide the HUD; visible overlays probably prevent "optimized compositing" (direct-to-display) in full screen (inferred from the metric's "full screen … didn't require compositing" wording). Check with `AVVideoPerformanceMetrics`.

### Gaps
- `NSGlassEffectView.Style` cases weren't enumerated.
- The Human Interface Guidelines for media overlays weren't fetched.
- The power cost of glass over HDR video and its legibility haven't been measured.

## Implications for a new Mac player

### Takeaway
- **Engine core:** build it on `AVSampleBufferDisplayLayer` with `AVSampleBufferVideoRenderer`, `AVSampleBufferAudioRenderer` and `AVSampleBufferRenderSynchronizer`, fed compressed packets from the Rust demuxer wherever Apple can decode them. Use FFmpeg-decoded `CVPixelBuffer`s/PCM as the fallback. That one design gives hardware decode, HDR/DV tone mapping, Atmos/spatial audio, Picture in Picture and power-efficient full-screen output.
- **Abstraction layer:** design it from day one for two API generations: macOS 26 (enqueue/`requestMediaDataWhenReady`, MediaPlayer Now Playing) and macOS 27 (async Receivers, the Now Playing framework).

### Cited Findings
- The macOS 27 Receiver API and deprecations: section 1 ([AVQueuedSampleBufferRendering](https://developer.apple.com/documentation/avfoundation/avqueuedsamplebufferrendering)).
- HDR tone mapping handled by `AVSampleBufferDisplayLayer` ([Metal HDR article](https://developer.apple.com/documentation/metal/displaying-hdr-content-in-a-metal-layer)), and the Dolby Vision profile rules ([HLS spec](https://developer.apple.com/documentation/http-live-streaming/hls-authoring-specification-for-apple-devices)).
- AV1 hardware on M3 and later ([Newsroom](https://www.apple.com/newsroom/2023/10/apple-unveils-m3-m3-pro-and-m3-max-the-most-advanced-chips-for-a-personal-computer/)).
- Now Playing framework: don't mix it with MediaPlayer ([Now Playing](https://developer.apple.com/documentation/nowplaying)).
- `VTFrameProcessor` limits ([LL interpolation](https://developer.apple.com/documentation/videotoolbox/vtlowlatencyframeinterpolationconfiguration), [super resolution](https://developer.apple.com/documentation/videotoolbox/vtsuperresolutionscalerconfiguration)).

### Inferences
**Recommended APIs per job (macOS 26 baseline → macOS 27 additions)**

| Job | macOS 26 | macOS 27+ |
|---|---|---|
| Video output, HDR/DV tone mapping | `AVSampleBufferDisplayLayer` + `sampleBufferRenderer` (14+); `enqueue`/`requestMediaDataWhenReady` | Same layer, using `sampleBufferReceiver(adding:)` → `AVSampleBufferVideoRenderer.Receiver` (async `enqueue`, `EnqueueResult`, `renderingEventsAfterFinishedEnqueuing`) |
| A/V sync, rate, seek | `AVSampleBufferRenderSynchronizer` with `setRate(_:time:atHostTime:)` and `delaysRateChangeUntilHasSufficientMediaData` (11.3); `audioTimePitchAlgorithm` | `removeReceiver(_:at:)`; audio receiver `flush(fromSourceTime:)` |
| Decode | Compressed passthrough for H.264, HEVC, DV (`dvh1`) and ProRes, plus AV1 on M3+; FFmpeg videotoolbox hwaccel; FFmpeg software (dav1d etc.) | Same |
| Audio | `AVSampleBufferAudioRenderer`: compressed AAC/ALAC/AC-3/E-AC-3(JOC)/FLAC/Opus/MP3; FFmpeg PCM for TrueHD/DTS; `allowedAudioSpatializationFormats` (12+) | Audio Receiver events: output configuration change, automatic flush |
| Custom pixels (AI upscaling, shaders, subtitles in PiP) | `CAMetalLayer` EDR + `CAEDRMetadata` (10.15) + `CAMetalDisplayLink` (14); `CALayer.preferredDynamicRange`/`contentsHeadroom` (26) | Same |
| Picture in Picture | `AVPictureInPictureController.ContentSource(sampleBufferDisplayLayer:playbackDelegate:)` (12+) | Same |
| Now Playing / media keys | `MPNowPlayingInfoCenter` + `MPRemoteCommandCenter` (10.12.2) | Now Playing framework `MediaSession` (27); never mixed with MediaPlayer |
| Keep display awake | `AVSampleBufferDisplayLayer.preventsDisplaySleepDuringVideoPlayback` (10.15) | Same |
| AI subtitles | `SpeechAnalyzer` + `SpeechTranscriber` (26), `DictationTranscriber` fallback, `AssetInventory` | Same (system-generated subtitles are `AVPlayer`-oriented) |
| Subtitle translation | `TranslationSession` (15); `init(installedSource:target:)` (26); `.highFidelity` strategy (26.4) | Same |
| Upscaling / smooth motion | MetalFX or custom (not researched); `VTFrameProcessor` low-latency interpolation at 1080p or below | LL `maximumPixelCount(forSpatialScaleFactor:)` queries |
| Intro/credits detection | Own audio fingerprinting + `SNClassifySoundRequest` (12) + Vision OCR (`RecognizeTextRequest`, 15) | + Music Understanding (27) |
| File access | Security-scoped bookmarks; `NSFilePresenter` for sidecar files | Same |
| Untrusted-file isolation | XPC service (Swift `XPCListener`) for FFmpeg parsing | Same |
| Finder integration | `QLThumbnailProvider` (10.15) + `QLPreviewingController`/`QLPreviewProvider` with an embedded decoder | Same |
| Player controls (HUD) | SwiftUI `glassEffect(.clear)` / `NSGlassEffectView` (26) | `NSGlassEffectView.effectIsInteractive` (27) |

**Known pitfalls**
1. **Receiver API.**
   - macOS 27 deprecates the whole `AVQueuedSampleBufferRendering` surface.
   - The Receiver replacement may be Swift-only (third-party report).
   - Keep a Swift shim between Rust and AVFoundation, with an `if #available(macOS 27, *)` branch.
2. **Dolby Vision.**
   - FFmpeg's VideoToolbox hwaccel ignores DV config.
   - Profile 7 isn't supported by Apple.
   - Profile 5 has no HDR10 fallback.
   - Dolby Vision works only via compressed passthrough with a correct format description (`dvh1`, `hvcC` and `dvcC`/`dvvC` atoms), and that needs prototyping.
3. **AV1 through VideoToolbox.**
   - It needs `av1C` with the sequence header OBU appended, plus an in-band sequence header on the first frame.
   - On M1/M2, `Require` hardware fails, so fall back to dav1d.
4. **VTFrameProcessor.**
   - Low-latency super-resolution covers about 720p of input.
   - Interpolation fails silently above 1080p (third-party report).
   - `frameSupportedPixelFormats` is unreliable.
   - The async `process()` reportedly does nothing.
   - The quality super-resolution scaler needs a model download with user consent.
   - Always check `isSupported`, the dimension and pixel-count limits (27), and validate the output.
5. **Picture in Picture shows only the layer.** Separately drawn subtitles and HUD won't follow it.
6. **Now Playing:** mixing the MediaPlayer APIs with the new framework is "undefined behavior".
7. **Spatial audio and bundling:** spatial audio through `AVSampleBufferAudioRenderer` may misbehave when not run from a proper app bundle (mpv's warning).
8. **No E-AC-3/TrueHD/DTS-HD HDMI passthrough** is documented. TrueHD Atmos becomes a 7.1 bed after FFmpeg decoding.
9. **No refresh-rate matching API on macOS** (`AVDisplayCriteria` is tvOS/visionOS only). Adaptive-Sync needs full screen. The sample-buffer layer's ProMotion behaviour is undocumented.
10. **Sandbox.**
    - External-drive libraries need bookmarks that can go stale.
    - Sidecar subtitles need `NSFilePresenter`.
    - From macOS 14, the container is tied to the code signature, which can prompt users when App Store and development builds are both installed.
11. **Apple's macOS 27 generated subtitles and caption-preview APIs target `AVPlayer`/`AVPlayerLayer`.** A custom engine must build its own equivalents.

**What to prototype first (in order)**
1. **Core loop.** Rust MKV demuxer → Swift shim → sample-buffer layer, synchronizer and audio renderer. Test with an HEVC Main10 HDR10 MKV and E-AC-3 JOC. Measure:
   - A/V sync drift over 2 hours
   - seek latency
   - rate changes with `timeDomain`
   - `AVVideoPerformanceMetrics` (dropped frames, optimized compositing in full screen)
   - spatial audio with AirPods
   - Picture in Picture
2. **Dolby Vision matrix.** Test P5, P8.1 (`dvh1`+`dvvC` vs. `hvc1`+`dvvC`), P8.4, and P7→8.1 via libdovi on the fly. Check each on an XDR MacBook Pro, an SDR external display and an HDR10 external display.
3. **Codec fallback paths.**
   - AV1 on M1/M2 (dav1d → `CVPixelBuffer` → layer) vs. M3 and later (passthrough).
   - VP9 with `VTRegisterSupplementalVideoDecoderIfAvailable`.
   - TrueHD/DTS → PCM 7.1.
4. **macOS 27 port.** Move the same loop to the Receiver API behind availability checks.
5. **Subtitles AI.** Run `SpeechTranscriber` over a 2-hour film on an M1 (speed, timestamp alignment, accuracy). Then batch-translate the cues with `TranslationSession`.
6. **Video effects.** Benchmark `VTFrameProcessor` low-latency interpolation and super-resolution at 720p/1080p on M1 vs. M3/M4 against MetalFX.
7. **Sandbox and Finder.**
   - Bookmark flows on external drives.
   - An XPC demux service (measure overhead).
   - A `QLThumbnailProvider` for MKV.

### Gaps
- Not yet confirmed:
  - The exact macOS DV local-playback support matrix.
  - `AVSampleBufferAudioRenderer`'s compressed-format list and Atmos behaviour.
  - Refresh-rate behaviour on ProMotion.
  - How visible the Receiver API is to Obj-C.
- Missing data: per-chip limits for M1/M2/M4 (4:2:2, VP9, AV1 level), `SpeechTranscriber` and Translation language lists, and M1 `VTFrameProcessor` performance. Each item above should be checked on hardware or in the Xcode 27 SDK before committing to the architecture.
