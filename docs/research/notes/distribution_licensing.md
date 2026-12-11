# Licensing, legal, distribution and open-source operations for a free MPL-2.0 Mac video player that bundles FFmpeg (as of 11 December 2026)

Scope: a free, open-source (MPL-2.0) video player for Apple silicon Macs (macOS 26+), with a Rust engine on an LGPL build of FFmpeg plus libass, dav1d and similar libraries, and a Swift/SwiftUI app. It ships first as a signed direct download with automatic updates, is built so a Mac App Store version stays possible, and is funded by optional "coffee" donations.

Conventions used in these notes:
- **[LAWYER]** marks a point where a qualified lawyer's view would change the decision. Nothing here is legal advice.
- **[DATED yyyy]** marks a source older than 2026, or superseded, that is cited for history or because nothing newer was found.
- "Fact" bullets are under Cited Findings. My own reasoning is under Inferences. Opinions in sources are labelled "(opinion)".

---

## 1. Licence compatibility: MPL-2.0 app code + LGPL-2.1+ FFmpeg + ISC libass + BSD dav1d + others

### Takeaway
The combination is compatible if FFmpeg is built LGPL-only (no `--enable-gpl`, no `--enable-nonfree`, and ideally no `--enable-version3`) and every GPL-only add-on is left out. MPL-2.0 adds only light, file-level duties: publish the source of the MPL files, and the binary may ship under other terms. The real duties come from the LGPL parts (FFmpeg, and libplacebo or FriBidi if used). You must ship or host the exact matching source, let users swap or relink the library, allow reverse engineering for debugging, and add no further restrictions. FFmpeg's own checklist assumes dynamic linking. Because the entire app is open source, users can always rebuild it against a modified FFmpeg, which is the strongest practical answer to the LGPL relinking requirement **[LAWYER: confirm for the App Store case]**. For the App Store, MPL is fine (VLC for iOS precedent). LGPL in the App Store has long been argued over, with no authoritative ruling.

### Cited Findings
**FFmpeg's licence and checklist**
- FFmpeg is "licensed under the GNU Lesser General Public License (LGPL) version 2.1 or later." Optional parts are GPL v2+, and if you use them the GPL applies to all of FFmpeg. FFmpeg is not offered under any other terms, including commercial terms for payment. — [ffmpeg.org/legal](https://ffmpeg.org/legal.html)
- FFmpeg's LGPL compliance checklist (paraphrased; [ffmpeg.org/legal](https://ffmpeg.org/legal.html)):
  - Build without `--enable-gpl` and `--enable-nonfree`.
  - Use dynamic linking. The page does not discuss static linking.
  - Distribute FFmpeg's source whether or not you modified it, matching the binaries exactly, with a diff of your changes and the configure line in a text file in the source root.
  - Host the source on the same web server as the binary.
  - Put a notice on every download page, and mention the LGPL use in the About box and the EULA.
  - State in the EULA that you do not own FFmpeg, and remove any ban on reverse engineering, in every translation.
  - Don't misspell "FFmpeg" or obfuscate DLL names.
  - Repeat these checks for any LGPL library compiled into FFmpeg.
  - Make sure no GPL library (notably libx264) is used.
- The page says nothing about the App Store or iOS. — [ffmpeg.org/legal](https://ffmpeg.org/legal.html)

**Which FFmpeg parts to avoid** — [FFmpeg LICENSE.md](https://raw.githubusercontent.com/FFmpeg/FFmpeg/master/LICENSE.md)
- **GPL internal parts (only with `--enable-gpl`):** some x86 asm optimisations and many libavfilter filters, including `vf_blackframe`, `boxblur`, `colormatrix`, `cropdetect`, `delogo`, `eq`, `fspp`, `histeq`, `hqdn3d`, `kerndeint`, `mcdeint`, `mpdecimate`, `nnedi`, `owdenoise`, `perspective`, `phase`, `pp7`, `pullup`, `repeatfields`, `sab`, `signature`, `smartblur`, `spp`, `stereo3d`, `super2xsai`, `tinterlace`, `uspp` and `vaguedenoiser`. `vf_lensfun` is GPLv3. "None of these parts are used by default."
  - Practical note: deinterlacers such as `yadif`, `bwdif` and `w3fdif` are not on the list. `pullup`, `kerndeint`, `mcdeint` and `tinterlace` are.
- **External libraries that force GPLv2:** avisynth, frei0r, libcdio, libdavs2, librubberband, libvidstab, libx264, libx265, libxavs, libxavs2, libxvid. smbclient forces GPLv3.
- **Libraries that need `--enable-version3`:** LGPLv3 (gmp, libaribb24, liblensfun) and Apache-2.0 (mbedTLS, RK MPI, OpenCORE, VisualOn, libastcenc). The Apache-2.0 ones are "incompatible with the LGPL v2.1 and the GPL v2".
- **Nonfree (need `--enable-nonfree`):** Fraunhofer FDK AAC and OpenSSL. "Enabling `--enable-nonfree` makes the resulting binary unredistributable."

**MPL-2.0 (Mozilla FAQ)** — [MPL 2.0 FAQ](https://www.mozilla.org/en-US/MPL/2.0/FAQ/)
- MPL code may be combined with (L)GPL code as a "Larger Work" under §3.3. Plain MPL-2.0 is (L)GPL-compatible unless the author actively adds the Exhibit B "Incompatible With Secondary Licenses" notice (Q14, Q25). **Don't add Exhibit B.**
- **Binary distribution (Q8, Q9):** you must tell recipients where to get the source of the MPL files, and that it is available under the MPL. An unnecessary courier-style mechanism is "not reasonable" (Q26).
- **Different licence for the executable (§3.2(b), Q7):** the executable may be under other terms provided they "must not restrict a recipient's rights under the MPL". This is what makes MPL App-Store-friendly.
- **Static linking (Q11):** MPL permits static linking into a larger work.
- **Notices:** put the Exhibit A header in each source file, or use an SPDX identifier (Q4, Q22, Q27). A machine-readable SPDX ID "can meet the requirements".

**LGPL-2.1 text** — [GNU LGPL-2.1](https://www.gnu.org/licenses/old-licenses/lgpl-2.1.html)
- §6 lets you distribute a "work that uses the Library" combined with it under your own terms, provided "the terms permit modification of the work for the customer's own use and reverse engineering for debugging such modifications". You must also do one of the following:
  - (a) ship complete library source plus the work as object or source code, so the user can relink;
  - (b) use "a suitable shared library mechanism" that "uses at run time a copy of the library already present on the user's computer system";
  - (c) include a written offer valid at least three years;
  - (d) offer equivalent access to copy the source "from the same place" as the binary;
  - (e) verify the user already has the materials.
- §10: "You may not impose any further restrictions on the recipients' exercise of the rights granted herein."
- §3 allows a one-way conversion of a copy to GPL. This is not needed here.

**Licences of the other components** (GitHub licence detection, queried 11 Dec 2026 via `api.github.com/repos/...`)
- [libass](https://github.com/libass/libass): ISC.
- [dav1d](https://github.com/videolan/dav1d): BSD-2-Clause.
- [libplacebo](https://github.com/haasn/libplacebo): LGPL-2.1.
- [FriBidi](https://github.com/fribidi/fribidi), a libass dependency: LGPL-2.1.
- HarfBuzz, FreeType, mpv, FFmpeg and Sparkle show "NOASSERTION" (custom or multiple licences), so read their files directly:
  - [FreeType](https://freetype.org/license.html) is dual FTL / GPLv2. Choose the FTL, which requires a credit in documentation.
  - [HarfBuzz COPYING](https://github.com/harfbuzz/harfbuzz/blob/main/COPYING) is "Old MIT".
  - [Sparkle](https://github.com/sparkle-project/Sparkle/blob/2.x/LICENSE) is MIT-style with bundled third-party notices.

**Hardened runtime and replaceable libraries** — [Apple, Hardened Runtime](https://developer.apple.com/documentation/security/hardened-runtime)
- Library validation blocks loading frameworks that are not signed by Apple or by your own team. `com.apple.security.cs.disable-library-validation` "loads arbitrary plug-ins or frameworks, without requiring code signing".
- "Shared libraries, frameworks, and in-process plug-ins inherit the entitlements of their host executable."
- Apple engineers on the developer forums recommend leaving library validation on, and report that disabling it can complicate Gatekeeper. — [Apple Developer Forums 673889](https://developer.apple.com/forums/thread/673889), [706437](https://developer.apple.com/forums/thread/706437)

**Precedents**
- **VLC engine relicensed to LGPL:** VideoLAN relicensed libVLC/libVLCcore from GPL to LGPL so that apps on the engine could use non-GPL licences (Dec 2011). Modules followed in 2012–13. — [VideoLAN press: LGPL libVLC](https://videolan.org/press/lgpl-libvlc.html), [lgpl-modules](https://images.videolan.org/press/lgpl-modules.html), [J-B Kempf relicensing series](https://jbkempf.com/blog/How-to-properly-relicense-a-large-open-source-project-part-3/) **[DATED 2011–2013]**
- **VLC for iOS back in the App Store:** it returned on 19 July 2013, rewritten and licensed "MPLv2 and GPLv2" for App Store compatibility. The UI is MPL; libVLC stays LGPL. — [The Next Web](https://thenextweb.com/news/vlc-for-ios-will-return-to-the-app-store-on-july-19-full-re-write-open-source-licensed-under-mplv2-and-gplv2), [Slashdot](https://news.slashdot.org/story/13/07/18/1943202/vlc-for-ios-returns-on-july-19-rewritten-and-fully-open-sourced) **[DATED 2013]**
  - (opinion) Bradley Kuhn of the Software Freedom Conservancy criticised the relicensing as App-Store-driven. — [ebb.org](https://www.ebb.org/bkuhn/blog/2012/11/22/vlc-lgpl.html) **[DATED 2012]**
- **Comparable Mac apps** (GitHub API, 11 Dec 2026): [IINA](https://github.com/iina/iina) is GPL-3.0 (a video player on mpv/FFmpeg, distributed outside the App Store). Ice and AltTab are GPL-3.0. Stats and Maccy are MIT. Rectangle shows NOASSERTION (custom MIT-style file).
- **LGPL in the App Store is unresolved:**
  - FFmpeg trac #1229, "LGPL is not compatible with IOS", was closed wontfix. A developer there noted that static linking is the only App Store route, which some argue breaks relinking. — [FFmpeg trac 1229](https://trac.ffmpeg.org/ticket/1229), [ffmpeg-trac mail 2012](https://ffmpeg.org/pipermail/ffmpeg-trac/2012-April/006331.html) **[DATED 2012]**
  - Apple's forum answer on LGPL in the Mac App Store: allowed, but "you are responsible for all code in your app". — [Apple forums 27709](https://developer.apple.com/forums/thread/27709) **[DATED 2015–16]**
  - (opinion) Cocoa-dev posters proposed relink kits (object files plus a script) or putting LGPL code in a separate framework. — [cocoa-dev 2016](https://lists.apple.com/archives/cocoa-dev/2016/Jan/msg00289.html)
  - (opinion) A VideoLAN forum post argues that App Store code-signing requirements conflict with the LGPL's library-replacement right. — [VideoLAN forum](https://forum.videolan.org/viewtopic.php?p=535282)

### Inferences
- **Recommended linking model:**
  - Build FFmpeg as shared `.dylib`s (`--enable-shared --disable-static`, no `--enable-gpl` / `--enable-nonfree` / `--enable-version3`), embed them in `Contents/Frameworks`, and link the Rust engine to them dynamically (e.g., `ffmpeg-sys-next` with dynamic linking).
  - Permissive libraries (dav1d, libass, HarfBuzz) can be static or dynamic.
  - LGPL libraries (FFmpeg, libplacebo, FriBidi) should be dynamic to match FFmpeg's checklist.
- **Relinking under the hardened runtime:**
  - A user-replaced dylib will fail library validation unless the user re-signs the bundle, or the app ships with `disable-library-validation`, which weakens security.
  - The cleanest answer is that the whole app is open source: publish exact build scripts, the FFmpeg configure line and the corresponding source on the same release page. Any user can then rebuild with a modified FFmpeg, which satisfies §6(a)/(d) in spirit and letter **[LAWYER: confirm this is sufficient for signed and App Store binaries]**.
- **Hard rule for CI:** a configure-flag audit that fails the build if `--enable-gpl`, `--enable-nonfree` or `--enable-version3` appears, or if `ffmpeg -L` / `avcodec_license()` returns anything other than "LGPL version 2.1 or later".
- **Filter choices for the player:**
  - LGPL deinterlacing: use `bwdif`, `yadif`, or VideoToolbox / Metal deinterlace, not `pullup`, `kerndeint` or `mcdeint`.
  - Avoid GPL post-processing filters such as `hqdn3d`, `pp7` and `spp`.
  - For audio time-stretching, use FFmpeg's `atempo` (LGPL) or Apple's AudioUnit time-pitch, not librubberband, which is GPL.
- **Licence files to ship:** an `Acknowledgements` / `THIRD-PARTY-NOTICES` file listing every component and licence (FFmpeg LGPL text, ISC, BSD-2, MIT, FTL credit), surfaced in the About window and on the website.
- **App Store terms:** MPL §3.2(b) makes it easy to ship the binary under a store EULA as long as source rights aren't restricted. The friction is LGPL §6 (reverse-engineering permission) and §10 (no further restrictions) against Apple's standard EULA and usage rules. Supplying a custom EULA in App Store Connect that expressly permits reverse engineering and points to the source is the usual mitigation **[LAWYER]**. See section 4.

### Gaps
- I could not fetch VLC for iOS's current COPYING file (code.videolan.org returned an anti-bot page), so the current wording of its dual licence is not confirmed here.
- I found no court decision or FSF/SFC statement dated 2024–2026 on LGPL apps in the Mac App Store. The status is unresolved and opinion-based.
- I found no authoritative source on whether ad-hoc re-signing a Developer ID app after swapping a dylib satisfies LGPL §6(b) under library validation.

---

## 2. Codec patents and trademarks for free distribution (HEVC, AVC, AC-3/E-AC-3, DTS, Dolby Vision, Dolby Atmos)

### Takeaway
By December 2026 most legacy codec patents have run out:
- MPEG-4 Visual's last patent expired in July 2026, AC-3's in 2017, and E-AC-3's last US patent reportedly in January 2026.
- H.264's last major US patent is expected around November 2027.
- HEVC is still heavily patented across several pools.
- Dolby Vision and Dolby Atmos are proprietary technologies and registered trademarks.

Free open-source players (VLC, mpv, IINA) ship full FFmpeg decoders and do not buy pool licences. VideoLAN relies on European non-patentability and on being outside US jurisdiction. Pools do treat free binaries as licensable units: Cisco pays H.264 royalties on the free OpenH264 binaries. Decoding through Apple's VideoToolbox/AudioToolbox moves the decoding to Apple's licensed implementation and reduces exposure, though it does not legally eliminate it **[LAWYER]**. Name formats in plain text to describe a file, never use Dolby/DTS logos, and never imply certification.

### Cited Findings
**What the open-source projects say**
- **FFmpeg on patents:** "We do not know, we are not lawyers so we are not qualified to answer this." Private use carries little concern. Commercial products face more risk, and MPEG LA "is vigilant and diligent about collecting". — [ffmpeg.org/legal](https://ffmpeg.org/legal.html)
- **VideoLAN on patents:** "Neither French law nor European conventions recognize software as patentable … Therefore, software patents licenses do not apply on VideoLAN software". "VideoLAN is NOT a US-based organization and is therefore outside US jurisdiction". — [videolan.org/legal](https://www.videolan.org/legal.html)
- **VideoLAN on trademarks** (list updated 10/2025): its trademarks "will not block any normal use and redistribution of the open source software", but using them for non-open-source software is "STRICTLY forbidden". — [videolan.org/legal](https://www.videolan.org/legal.html)

**HEVC**
- **HEVC Advance's 2016 software policy:** no royalties on HEVC in application software downloaded to phones or PCs after the device's first sale, when decoding runs entirely in software on a general-purpose CPU. It covered only HEVC Advance's own claims, not MPEG LA's or Technicolor's. — [Streaming Media 2016](https://www.streamingmedia.com/Articles/News/Online-Video-News/HEVC-Advance-Makes-Some-Software-Royalty-Free-114938.aspx), [Beamr](https://blog.beamr.com/2016/11/30/patent-pool-hevc-advance-responds-announces-royalty-free-hevc-software/) **[DATED 2016]**
- **Access Advance's current FAQ** (2026 page) is less generous: "In general, HEVC software downloaded by users requires a license", though "there are some situations wherein a license is not needed" (unspecified). It also says no royalty is due for a country where no essential patent is in force at either the manufacturing or the sales location. — [Access Advance FAQ](https://accessadvance.com/faq/)
  - **Conflict:** the 2016 policy and the current FAQ differ, and the FAQ does not mention open-source or free software.
- **Pool consolidation:** Via LA (formed when Via Licensing acquired MPEG LA, April 2023) runs the AVC and HEVC/VVC pools and announced a new HEVC/VVC rate structure from 1 Oct 2025. — [Via LA HEVC/VVC](https://www.via-la.com/licensing/hevc), [Wikipedia: Via LA](https://www.wikipedia.com/wiki/Via-LA)
  - Law360 reported a planned takeover of Via LA's HEVC/VVC program administration by Access Advance (unconfirmed here). — [Law360/MLex](https://www.law360.com/mlex/articles/2422258/combined-access-advance-via-la-codec-pools-could-fend-off-av1-threat)

**AVC/H.264 and MPEG-4 Visual**
- AVC's last major US patent, US 7826532, is expected to expire around 29 Nov 2027. — [TechTimes](https://www.techtimes.com/articles/320983/20260719/last-mpeg-4-visual-patent-expires-today-freeing-divx-xvid-globally.htm)
- A community tracker lists Brazil's last AVC patent at 2030-11-10 and Europe's last at 2025-01-26. — [Wikimedia Meta: H.264 patents](https://meta.wikimedia.org/wiki/Have_the_patents_for_H.264_MPEG-4_AVC_expired_yet%3F) (community-maintained)
- VIA's 1 May 2026 AVC list showed 2,647 active and 6,500 expired or removed entries. — [IPKat, July 2026](https://ipkitten.blogspot.com/2026/07/guestpost-sep-licensing-when-patent.html)
- MPEG-4 Visual (DivX/Xvid): the last patent expired in July 2026. — [TechTimes 2026-07-19](https://www.techtimes.com/articles/320983/20260719/last-mpeg-4-visual-patent-expires-today-freeing-divx-xvid-globally.htm), [Linuxiac](https://linuxiac.com/the-last-mpeg-4-visual-patent-has-expired/), [It's FOSS](https://itsfoss.com/news/mpeg-4-visual-patent-expiry/)
- **Free binaries still count as licensed units:**
  - Cisco releases OpenH264 binaries and pays the MPEG LA AVC royalties for them. Projects that build from source "are responsible for their own royalties", and other patent holders outside the pool aren't covered. — [Wikipedia: OpenH264](https://en.wikipedia.org/wiki/OpenH264), [IETF rtcweb list](https://mailarchive.ietf.org/arch/msg/rtcweb/x9OHYrrQFUlZ_NMlfYj117MXOsE/) **[DATED 2013]**
  - Debian notes the coverage applies only under conditions such as displaying an attribution string. — [Debian copyright](https://metadata.ftp-master.debian.org/changelogs/main/o/openh264/stable_libopenh264-cisco7.copyright)

**Apple's own codec notices (macOS Tahoe 26 licence, EA1955, §14C–D)** — [macOS Tahoe 26 SLA (PDF)](https://www.apple.com/legal/sla/docs/macOSTahoe.pdf), text extracted 11 Dec 2026
- "This product is licensed under the MPEG-4 Visual Patent Portfolio License for the personal and non-commercial use of a consumer…"
- "THE AVC FUNCTIONALITY IN THIS PRODUCT IS LICENSED HEREIN ONLY FOR THE PERSONAL AND NON-COMMERCIAL USE OF A CONSUMER…"
- The English text has no HEVC notice and no mention of Dolby.

**AC-3, E-AC-3 and DTS**
- AC-3's last relevant Dolby patent reportedly expired on 20 March 2017. — [Wikipedia talk: Dolby Digital](https://en.wikipedia.com/wiki/Talk:Dolby_Digital) (weak source)
- E-AC-3's last patent, US7516064, has an adjusted expiry of 2026-01-30 per Google Patents, as reported by Phoronix (not a lawyer). — [Phoronix (via mirror)](https://hn.jakechampion.name/reader/https://www.phoronix.com/news/Dolby-Digital-Plus-E-AC3-2026)
- (opinion) FFmpeg users have argued that AC-3/E-AC-3 decoding needs no Dolby licence once the patents lapsed. — [libav-user 2022](https://ffmpeg.org/pipermail/libav-user/2022-August/013128.html)
- DTS sent VideoLAN a patent letter over libdts in 2004. — [libdca-devel 2004](https://mailman.videolan.org/pipermail/libdca-devel/2004-December/000038.html) **[DATED 2004]**
- FFmpeg now has a native DTS decoder that absorbed dcadec. — [foo86/dcadec](https://github.com/foo86/dcadec)

**Dolby trademarks**
- Dolby requires a trademark acknowledgement wherever its logo or trademark appears in marketing, and may revoke permission. — [Dolby brand identity](https://dolby.com/es/descubre-dolby/corporate/brand-identity)
- Dolby Atmos logo artwork must be submitted for Dolby review. — [Dolby games: logos & guidelines](https://developer.dolby.com/dolby-games/logos-guidelines)
- Dolby Vision brand guidelines (v1.0, May 2020) cover trademark use. — [Dolby Vision brand guidelines](https://games.dolby.com/globalassets/games-2.0/logos-and-guidelines-downloads/vision/dolby-vision-brand-guidelines_v01_200507.pdf) **[DATED 2020]**
- DOLBY VISION and DOLBY ATMOS are registered to Dolby Laboratories Licensing Corp. Some registrations cover software. — [Justia trademarks](https://trademarks.justia.com/owners/dolby-laboratories-licensing-corporation-2454048/page2)

**Nominative fair use (US)**
- A defendant may use a mark "only to accurately identify the plaintiff's product" and not as its own trademark. In the Ninth Circuit the plaintiff bears the burden of disproving this. — [9th Cir. Model Jury Instr. 15.26](https://www.ce9.uscourts.gov/jury-instructions/civil/chapter-15/15-26-defenses-nominative-fair-use/)
- Use only as much of the mark as needed, and don't imply sponsorship. — [Wikipedia: Nominative use](https://en.wikipedia.org/wiki/Nominative_use), [FSF model trademark guidelines](https://static.fsf.org/nosvn/licensing/2020/ModelTrademarkGuidelinesv1.0.pdf)

### Inferences
- **Practical risk ranking for a free, donation-funded, non-US-incorporated (or individual) project, from highest to lowest:**
  1. HEVC: several active pools plus individual holders; AV1 and VP9 are royalty-free alternatives.
  2. Dolby Vision and Dolby Atmos: proprietary technology plus aggressive brand control.
  3. H.264 until about late 2027.
  4. DTS-HD extensions (uncertain).
  5. E-AC-3, AC-3 and MPEG-4 Visual: effectively expired.

  Enforcement against free open-source players has historically been absent (VLC, mpv and IINA have shipped decoders for over 15 years), but that is not a legal safe harbour **[LAWYER]**.
- **VideoToolbox reduces exposure.** Default to VideoToolbox hardware decode for H.264 and HEVC on Apple silicon, and AudioToolbox where available. Apple, which pays the pool licences for its hardware and OS, performs the patented decoding, and the app ships no patented decoder logic for those paths. Keeping FFmpeg's software decoders as a fallback (as VLC, IINA and mpv do) reintroduces the exposure for those code paths. A conservative build could ship FFmpeg with `--disable-decoder=hevc,h264` and rely on VideoToolbox. Weigh the cost: unsupported profiles such as H.264 Hi10P would no longer play **[LAWYER + engine trade-off]**.
- **Trademark-safe UI and marketing:**
  - Show format names as plain descriptive text in inspector and info panels ("HEVC Main 10", "Dolby Vision Profile 8.1", "E-AC-3 + JOC (Dolby Atmos)", "DTS-HD MA"). Never use logos.
  - Avoid headline marketing such as "Dolby Vision player" or "Dolby Atmos support", which can imply licensing or certification. Prefer "plays HDR10, HLG and Dolby Vision profile 5/8 files (tone-mapped)" with a footnote.
  - Add a trademark acknowledgement line on the website and in the About box ("Dolby, Dolby Vision and Dolby Atmos are trademarks of Dolby Laboratories…").
- **Dolby Vision rendering** (profile 5 reshaping via libplacebo, for example) and Atmos object rendering are the most legally sensitive features. Shipping them, versus handing those files to AVFoundation, which Apple licenses, is a product and legal decision **[LAWYER]**.

### Gaps
- Via LA's AVC FAQ URL returned 404. I could not quote current Via LA terms on free or open-source software decoders or on unit counting for free downloads.
- I found no current (2025–2026) statement from any HEVC pool specifically on free open-source players.
- I found no reliable source on whether DTS Coherent Acoustics core or DTS-HD patents have expired.
- I found no Dolby policy on descriptive (nominative) use of "Dolby Vision" or "Dolby Atmos" in software UI text.
- Whether calling VideoToolbox legally shifts infringement liability to Apple was not addressed by any source found **[LAWYER]**.

---

## 3. Distribution outside the App Store: Developer Program, Developer ID, notarization, hardened runtime, Gatekeeper (macOS 26), Sparkle 2, Homebrew, DMG

### Takeaway
A direct-download Mac app needs these, in order:
1. A paid Apple Developer Program membership (99 USD/year).
2. A Developer ID Application certificate.
3. Hardened runtime with a secure timestamp.
4. Notarization through `notarytool`.
5. Stapling the ticket to the DMG.

Since macOS 15, users can no longer Control-click past Gatekeeper, and on macOS 26 a quarantined app that isn't notarized is effectively unusable for ordinary users. Notarization is therefore mandatory in practice. Sparkle 2 (2.10.1, Oct 2026; macOS 12+) is the standard updater. It handles EdDSA-signed appcasts, delta updates, channels, phased rollouts, sandboxed apps through XPC services, and hosting archives on GitHub Releases (Rectangle does exactly this). Homebrew now disables casks that fail Gatekeeper (from 1 Sep 2026) and has numeric notability thresholds. A self-submitted cask needs 90 forks, 90 watchers or 225 stars.

### Cited Findings
**Apple Developer Program**
- "The Apple Developer Program is 99 USD per membership year." — [Apple: Enroll](https://developer.apple.com/programs/enroll/)
- **Individuals** need two-factor authentication and must use their legal name. "Your name will be displayed as the seller name of your apps on the App Store." — [Apple: Enroll](https://developer.apple.com/programs/enroll/)
- **Organizations** must be a legal entity ("We do not accept DBAs, fictitious business names, trade names, or branches") with a D-U-N-S Number, a work email on the organization's domain, and a functional public website. The organization name is shown as seller. — [Apple: Enroll](https://developer.apple.com/programs/enroll/)
- **Fee waivers** apply only to nonprofits, accredited educational institutions and government entities, not individuals or sole proprietors. Eligibility is reconfirmed at each renewal. — [Apple: Fee waivers](https://developer.apple.com/support/fee-waiver), [TechCrunch 2018](https://techcrunch.com/2018/01/03/apple-developer-program-fee-waivers-are-now-available-for-nonprofits-schools-and-government/) **[DATED 2018]**
  - Older coverage says paid apps or in-app purchases void the waiver (not confirmed on the current page).

**Notarization (Apple)** — [Apple: Notarizing macOS software](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)
- Requirements:
  - Sign every executable with a "Developer ID" certificate ("Don't use a Mac Distribution, ad hoc, Apple Developer, or local development certificate").
  - Enable the Hardened Runtime.
  - Include a secure timestamp.
  - No `com.apple.security.get-task-allow`.
  - Link against the macOS 10.9 SDK or later.
- "Starting November 1, 2023, the Apple notary service no longer accepts uploads from `altool` or Xcode 13 or earlier". Use `notarytool` or the Notary API.
- Scanning "usually takes less than an hour."
- "Beginning in macOS 10.15, all software built after June 1, 2019, and distributed with Developer ID must be notarized." Mac App Store apps need no notarization.
- You can notarize "an existing disk image, installer package, or ZIP archive containing your app".

**Hardened runtime entitlements** — [Apple: Hardened Runtime](https://developer.apple.com/documentation/security/hardened-runtime)
- Runtime exceptions:
  - `com.apple.security.cs.allow-jit`
  - `allow-unsigned-executable-memory`
  - `allow-dyld-environment-variables`
  - `disable-library-validation`
  - `disable-executable-page-protection`
  - `debugger`
- Resource access:
  - `com.apple.security.device.audio-input`
  - `device.camera`
  - personal-information keys
  - `com.apple.security.automation.apple-events`
- "Don't include an entitlement if the value is false."

**Gatekeeper on macOS 15 and 26**
- Apple, 6 Aug 2024: "In macOS Sequoia, users will no longer be able to Control-click to override Gatekeeper when opening software that isn't signed correctly or notarized. They'll need to visit System Settings > Privacy & Security". — [Apple Developer News](https://developer.apple.com/news/?id=saqachfa)
- macOS 26.0 skips the up-front XProtect scan when a quarantined, notarized app is first run. — [Eclectic Light, 30 Sep 2025](https://eclecticlight.co/2025/09/30/do-apps-launch-faster-in-macos-tahoe/)
- **Eclectic Light tests on macOS 26.6.1 (11 Aug 2026)**
  - A quarantined ad-hoc-signed app got a "Move to Trash" prompt with no option to run.
  - Unsigned apps were blocked in all tested conditions.
  - The "Anywhere" setting "merely enables you to run signed apps that haven't been notarised". It needs `sudo spctl --master-disable`, which `man spctl` no longer documents.
  - The tests did not cover a Developer ID-signed app that wasn't notarized.
  
  — [Eclectic Light](https://eclecticlight.co/2026/08/11/how-can-you-run-code-that-hasnt-been-notarised/)
- Apple DTS: notarisation "is necessary but not sufficient" to pass Gatekeeper. Signing structure and entitlements must also be right. — [Apple forums: Resolving Trusted Execution Problems](https://developer.apple.com/forums/thread/706442)
- One report says a notarized `.pkg` was rejected by `spctl --type install` on macOS 26.3 while `.app` bundles from the same pipeline passed. This is unresolved and anecdotal. — [Apple forums 817887](https://developer.apple.com/forums/thread/817887)

**Sparkle 2**
- **Version and requirements:**
  - Latest release 2.10.1 (published 25 Oct 2026). — [GitHub API: Sparkle releases](https://github.com/sparkle-project/Sparkle/releases)
  - "Runtime: macOS 12.0 or later on `2.x`". Build with the latest major Xcode or the one before. — [Sparkle README](https://github.com/sparkle-project/Sparkle/blob/2.x/README.markdown)
- **Keys and checks** — [Sparkle docs](https://sparkle-project.org/documentation/)
  - `generate_keys` stores the EdDSA private key in the login Keychain and prints the public key for `SUPublicEDKey`.
  - `-x` / `-f` export and import the private key, for example into CI.
  - Developer ID signing and notarization are recommended.
  - Sparkle checks every 24 h by default and asks permission on the second launch.
- **Publishing** — [Sparkle: Publishing](https://sparkle-project.org/documentation/publishing/)
  - Archive formats: `.dmg`, `.zip`, `.tar.*` and `.aar`. `.aar` needs Sparkle 2.7+ and `SUVerifyUpdateBeforeExtraction`. Preserve symlinks. For DMGs, APFS + lzfse is recommended.
  - `generate_appcast` signs enclosures and "automatically generates delta updates".
  - Feed features:
    - Phased rollout: `sparkle:phasedRolloutInterval`, 7 groups, not applied to critical updates or manual checks.
    - `<sparkle:criticalUpdate>`.
    - Channels: `<sparkle:channel>beta</sparkle:channel>` plus the `allowedChannels(for:)` delegate.
    - `sparkle:minimumSystemVersion`.
    - `sparkle:hardwareRequirements` = `arm64` (2.9+).
    - Informational updates.
    - Markdown release notes (2.9+, macOS 12).
- **`generate_appcast` options** (source, `2.x` branch) — [generate_appcast/main.swift](https://github.com/sparkle-project/Sparkle/blob/2.x/generate_appcast/main.swift)
  - `--download-url-prefix`, which allows hosting archives on GitHub Releases.
  - `--ed-key-file`, `--channel`, `--phased-rollout-interval` and `--critical-update-version`.
  - `--informational-update-versions`, `--minimum-update-version` and `--major-version`.
  - The maximum number of delta items per branch point, plus `--delta-compression`, `--maximum-versions`, `--release-notes-url-prefix`, `--full-release-notes-url` and `--link`.
- **Sandboxed apps** — [Sparkle: Sandboxing](https://sparkle-project.org/documentation/sandboxing/)
  - "The Installer XPC Service is required for Sandboxed applications" (`SUEnableInstallerLauncherService` = YES).
  - The Downloader XPC service (`SUEnableDownloaderService`) is needed only if the app lacks `com.apple.security.network.client`.
  - Add `com.apple.security.temporary-exception.mach-lookup.global-name` with `$(PRODUCT_BUNDLE_IDENTIFIER)-spks` and `$(PRODUCT_BUNDLE_IDENTIFIER)-spki`.
  - Sign the XPC services and helpers with `-o runtime`, and never use `--deep`.
- **Real-world GitHub Releases hosting:**
  - Rectangle v2.0.5 (20 Nov 2026) has these assets: `Rectangle2.0.5.dmg`, `.pkg`, `.zip` and five Sparkle `.delta` files (`Rectangle112-107.delta` …). — [GitHub API: Rectangle latest release](https://github.com/rxhanson/Rectangle/releases)
  - IINA v1.5.2 (29 Nov 2026) ships a single `.dmg`. — [GitHub: IINA releases](https://github.com/iina/iina/releases)

**Homebrew**
- **Gatekeeper rule:**
  - Cask apps "must pass Homebrew's Gatekeeper checks and must not require System Integrity Protection or Gatekeeper to be disabled or bypassed". — [Homebrew: Acceptable Casks](https://docs.brew.sh/Acceptable-Casks)
  - Casks are deprecated if the software "fails macOS Gatekeeper checks for supported OS versions" (`:fails_gatekeeper_check`). — [Homebrew: Deprecating, Disabling and Removing](https://docs.brew.sh/Deprecating-Disabling-and-Removing)
- **Timeline:**
  - Homebrew 5.0.0 (12 Nov 2025): "Casks without codesigning are deprecated. We will disable all Homebrew/homebrew-cask casks that fail Gatekeeper checks in September 2026." — [brew.sh 5.0.0](https://brew.sh/2025/11/12/homebrew-5.0.0)
  - Homebrew 6.0.0 (11 Jun 2026) said this was on track. — [brew.sh 6.0.0](https://brew.sh/2026/06/11/homebrew-6.0.0/)
  - Affected casks warn "will be disabled on 2026-09-01". — [PowerShell issue 26629](https://github.com/PowerShell/PowerShell/issues/26629)
- **Notability:**
  - "at least 30 forks, 30 watchers or 75 stars". A self-submission by the repo owner or a commit author whose email matches the homepage domain needs "at least 90 forks, 90 watchers or 225 stars".
  - "A code repository less than 30 days old is normally not eligible."
  - A recently released app with "substantial, independently verifiable public interest" may be reviewed as an exception.
  
  — [Homebrew: Package Acceptance Policy](https://github.com/Homebrew/brew/blob/master/docs/Package-Acceptance-Policy.md), [Acceptable Casks](https://docs.brew.sh/Acceptable-Casks)
- **Cask Cookbook:**
  - `auto_updates true` applies when the app has a "Check for Updates…" that itself downloads and installs.
  - `livecheck` can use `strategy :sparkle`, and Homebrew compares the feed's `minimumSystemVersion`.
  - A `zap` stanza is required (`zap :not_required` if nothing to remove).
  - Set `depends_on macos:` to the app's real minimum.
  
  — [Homebrew: Cask Cookbook](https://docs.brew.sh/Cask-Cookbook)
- Casks distribute "pre-built files published by the upstream developer". Downloads hidden behind account registration on an unrelated host aren't eligible. — [Acceptable Casks](https://docs.brew.sh/Acceptable-Casks)

**DMG tooling seen in practice**
- Stats' release workflow clones `create-dmg/create-dmg` (shell script) and builds `Stats.dmg` after notarizing. — [Stats release.yaml](https://github.com/exelban/stats/blob/master/.github/workflows/release.yaml)
- Sparkle recommends APFS images with lzfse compression for DMG updates. — [Sparkle: Publishing](https://sparkle-project.org/documentation/publishing/)

### Inferences
- **Recommended artefacts per release:**
  - A notarized, stapled `Tunnel-x.y.z.dmg` (APFS, lzfse) for humans and Homebrew.
  - A `Tunnel-x.y.z.zip` (`ditto -c -k --sequesterRsrc --keepParent`) or the same DMG as the Sparkle enclosure.
  - `.delta` files and `appcast.xml`, all uploaded to GitHub Releases and pointed to with `--download-url-prefix`.
  - Ship a DMG, not a `.pkg`. A drag-install app needs no installer, and there are `.pkg` Gatekeeper reports on macOS 26.3.
- **Entitlements for the Developer ID build of a media player:**
  - Hardened runtime with no exceptions, if possible.
  - Avoid `allow-jit` and `allow-unsigned-executable-memory`. FFmpeg and dav1d don't need JIT on arm64; verify libplacebo's shader compilation uses Metal and no JIT.
  - Add `com.apple.security.network.client` only if the app plays network URLs or checks for updates. Sparkle needs network access (or its Downloader XPC).
  - Add `com.apple.security.device.audio-input` only if a feature records audio (none expected).
  - App Sandbox ON in both builds (see section 4).
- **Homebrew:** submit once the repo clears 30 forks, 30 watchers or 75 stars, ideally via a non-author contributor to avoid the 225-star self-submission bar. Use `auto_updates true` (Sparkle), `livecheck strategy :sparkle` and `depends_on macos: ">= :tahoe"`.
- **Sparkle key hygiene:**
  - Generate the EdDSA key offline and store the exported key as a CI secret (`SPARKLE_ED_PRIVATE_KEY`, as AltTab does; see section 6).
  - Keep an offline backup. Losing it forces users to update manually.
  - Turn on `SURequireSignedFeed` so the appcast itself is signed.

### Gaps
- Apple's Developer ID page could not be fetched as text, so the Developer ID certificate validity period and post-expiry behaviour are not cited here. The general rule (secure timestamp keeps signatures valid) is from memory and unverified.
- Resolved in section 6: the `macos-26` arm64 image defaults to Xcode 26.6 (image 20261130), and `xcode-27` defaults to Xcode 27.1.
- The Eclectic Light tests did not cover the exact user experience for a Developer ID-signed but not notarized app on macOS 26. Nothing was found on macOS 27-specific Gatekeeper changes.

---

## 4. Keeping the Mac App Store door open: sandboxing a media player, tips/donations under 3.1.1 / 3.2.1, what to build now

### Takeaway
A Mac App Store build must:
- be sandboxed (2.4.5(i));
- not self-update (2.4.5(vii)), so Sparkle must be compiled out;
- not download code (2.4.5(iv), 2.5.2);
- include a privacy-policy link in App Store Connect and in the app (5.1.1).

Tipping the developer is explicitly allowed through in-app purchase: "Apps may use in-app purchase currencies to enable customers to 'tip' the developer" (3.1.1). In the US storefront, buttons and links to outside purchase methods currently need no entitlement (3.1.1(a), 3.1.3). Outside the US, a link out to Buy Me a Coffee or similar is not allowed. Apple's standard EULA forbids reverse engineering except where open-source licence terms allow it, and a custom EULA can replace it. That carve-out and the custom-EULA option are the hooks for LGPL compliance **[LAWYER]**. Build the direct-download app sandboxed from day one, with security-scoped bookmarks and related-item access for subtitles, so the App Store build is a configuration switch rather than a port.

### Cited Findings
**App Review Guidelines (page fetched 11 Dec 2026)** — [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
- **2.4.5 Mac App Store requirements:**
  - (i) "must be appropriately sandboxed".
  - (ii) "packaged and submitted using technologies provided in Xcode; no third-party installers", "self-contained, single app installation bundles".
  - (iii) no auto-launch at login without consent.
  - (iv) "may not download or install standalone apps, kexts, additional code, or resources to add functionality or significantly change the app".
  - (vi) no licence screens or keys.
  - (vii) "must use the Mac App Store to distribute updates; other update mechanisms are not allowed".
  - (ix) all localizations in the single bundle.
- **2.5.2:** apps "may not … download, install, or execute code which introduces or changes features or functionality".
- **3.1.1:**
  - "If you want to unlock features or functionality within your app … you must use in-app purchase."
  - "Apps may use in-app purchase currencies to enable customers to "tip" the developer or digital content providers in the app."
  - There is no donation sentence in 3.1.1.
- **3.1.1(a) and the US carve-out:**
  - Link entitlements "are not required for developers to include buttons, external links, or other calls to action in their United States storefront apps."
  - "In all other storefronts, except for the United States storefront … apps and their metadata may not include buttons, external links, or other calls to action that direct customers to purchasing mechanisms other than in-app purchase."
- **3.1.3:** apps "cannot, within the app, encourage users to use a purchasing method other than in-app purchase, except for apps on the United States storefront". "Developers can send communications outside of the app to their user base about purchasing methods other than in-app purchase."
- **3.2.1(vi):** "Approved nonprofits may fundraise directly within their own apps or third-party apps … and offer Apple Pay support."
- **3.2.2(iv):** collecting funds in-app "for charities and fundraisers" is unacceptable unless you are an approved nonprofit. Such apps "may only collect funds outside of the app, such as via Safari or SMS."
- **5.1.1(i):** "All apps must include a link to their privacy policy in the App Store Connect metadata field and within the app in an easily accessible manner". The policy must state what data, if any, is collected and uses, third-party sharing, and retention/deletion.

**Apple's standard EULA** — [Apple Standard EULA](https://www.apple.com/legal/internet-services/itunes/dev/stdeula/)
- The licence is "to use the Licensed Application on any Apple-branded products … as permitted by the Usage Rules".
- "You may not copy (except as permitted by this license and the Usage Rules), reverse-engineer, disassemble …". The restriction does not apply "to the extent as may be permitted by the licensing terms governing use of any open-sourced components included with the Licensed Application".
- Developers may instead provide "a custom end user license agreement".

**Sandbox file access for a player** — [Apple: Accessing files from the macOS App Sandbox](https://developer.apple.com/documentation/security/accessing-files-from-the-macos-app-sandbox)
- **User-selected files:** set "User Selected File" to Read Only. Open panels, save panels and "items dragged to your app's icon in the Dock" get security-scoped access automatically. Selecting a folder extends access recursively.
- **Security-scoped bookmarks:**
  - Create with `.withSecurityScope` (and `.securityScopeAllowOnlyReadAccess`). "You only need to create security-scoped bookmarks when your app might try to access the bookmarked resource after it exits and re-launches".
  - After resolving: call `startAccessingSecurityScopedResource()`, recreate stale bookmarks, then call `stopAccessingSecurityScopedResource()`.
- **Related items (sidecar subtitles):** add `NSIsRelatedItemType` = YES to the subtitle document types in `CFBundleDocumentTypes`. Then use an `NSFilePresenter` with `primaryPresentedItemURL` (the video) and `presentedItemURL` (the subtitle) through `NSFileCoordinator`. "The operating system automatically extends your app's sandbox to give your app access to the supporting file."
- **Standard folders:** apps can request capabilities for "Music, Movies, or Photos" folders.
- **Full disk access:** only the user can grant it in System Settings.

### Inferences
- **Build both flavours now from one codebase** (Xcode configurations or `#if APPSTORE`):
  - **Direct:** Developer ID, hardened runtime, App Sandbox ON, Sparkle with Installer XPC plus mach-lookup exceptions, donation link-outs.
  - **App Store:** Sparkle not linked at all, StoreKit consumable "coffee" tips, and no external donation links except in the US storefront if desired (check the storefront at runtime with `Storefront.current`).
  - Keep every entitlement identical except the Sparkle mach-lookup exception, so testing the direct build exercises the sandbox paths.
- **Sandbox-proof features to design in:**
  - Recents and resume-playback store security-scoped bookmarks, not paths.
  - Auto-loading sibling subtitles uses `NSIsRelatedItemType` for `.srt/.ass/.ssa/.vtt/.sup/.idx/.sub`.
  - "Open folder as playlist" uses folder selection, which gives recursive access.
  - Screenshots and exports go through a save panel or a user-chosen folder bookmark.
  - No helper tools in shared locations.
  - Fonts for libass come from the bundle or system font APIs (CoreText), not arbitrary paths.
- **App Store "coffees":**
  - Model them as consumable IAPs ("1 coffee", "10 coffees", "40 coffees") that unlock nothing. 3.1.1 explicitly permits tipping the developer.
  - Apple's commission applies: 15% under the [Small Business Program](https://developer.apple.com/app-store/small-business-program/) (developers with up to 1 million USD in proceeds).
  - Show the same tiers in the direct build through a web checkout.
- **Licensing for the App Store build:** ship a custom EULA in App Store Connect that keeps MPL/LGPL rights (reverse engineering for debugging, source location, relinking via public source). The standard EULA's open-source carve-out may already suffice **[LAWYER]**.

### Gaps
- I could not run searches (budget exhausted) to confirm the 2025–2026 litigation status of the US anti-steering injunction, or whether Apple charges any commission on US link-outs as of Dec 2026. The guideline text above is current; the commission question is open.
- No explicit Apple statement found on donation-only link-outs to an individual developer's tip page (as opposed to "purchasing digital content") outside the US. A conservative reading treats it as prohibited (3.1.1(a)/3.1.3).
- Resolved: the Movies-folder key is `com.apple.security.assets.movies.read-only` ("read-only access to the Movies folder", macOS 10.7+). Siblings: `…movies.read-write`, `…music.*`, `…pictures.*`, `com.apple.security.files.downloads.read-only`/`read-write`. — [Apple entitlement reference](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.assets.movies.read-only)

---

## 5. Donations: Buy Me a Coffee vs Ko-fi vs GitHub Sponsors vs Open Collective vs Liberapay, and in-app donation UX

### Takeaway
For one-time "coffee" tiers:
- **GitHub Sponsors is the cheapest and widest-reaching.** It charges 0% on sponsorships from personal accounts, lets the maintainer define one-time and monthly tiers, and pays out via Stripe Connect in 103 regions (or through a fiscal host).
- **Buy Me a Coffee** costs roughly 8–15% per payment all-in: a 5% platform fee plus Stripe's 2.9% + 0.30 USD, a 0.5% payout fee and +1% for non-US cards. It takes cards, Apple Pay and Google Pay without a GitHub account, and pays out via Stripe in 51 countries.
- **Liberapay** takes no cut but is recurring-only ("One-time donations aren't properly supported yet"), so it fits coffee tiers poorly.
- **Open Source Collective** charges a 10% host fee plus processor fees, and is aimed at org-owned, multi-contributor projects expecting over 600 USD a year.
- **Ko-fi's** current fees could not be verified (its site blocks automated fetches).

Respected free Mac apps put donations in the README, the FUNDING.yml Sponsor button and a quiet "Support this project" entry in settings, not in launch-time prompts.

### Cited Findings
**GitHub Sponsors**
- "GitHub Sponsors does not charge any fees for sponsorships from personal accounts". Organization-funded sponsorships carry up to 6% (3% card processing + 3% service). Sponsors choose "one-time or monthly payment amounts and benefits, all determined by the sponsored account". — [GitHub Docs: About GitHub Sponsors](https://docs.github.com/en/sponsors/getting-started-with-github-sponsors/about-github-sponsors)
- Anyone can sponsor, "but you must reside in a supported region to receive funds". — [GitHub Docs: About GitHub Sponsors](https://docs.github.com/en/sponsors/getting-started-with-github-sponsors/about-github-sponsors)
- **Supported regions (103, from the docs source on 11 Dec 2026):** these include the US, UK, all major EU states, Canada, Australia, Japan, India, Indonesia, Singapore, Hong Kong, South Korea, Brazil, Mexico, South Africa, Nigeria, Kenya, Egypt, Israel, Türkiye, Saudi Arabia, the United Arab Emirates, Qatar, Bahrain, Kuwait, Oman, Jordan and Vietnam. — [github/docs source: about-github-sponsors.md](https://github.com/github/docs/blob/main/content/sponsors/getting-started-with-github-sponsors/about-github-sponsors.md)
- **Fiscal hosts for payouts:** Hack Club, NumFOCUS, Open Collective Europe, Open Source Collective, the PSF, Radiant Earth and SPI. The choice is made at signup, and changing it requires GitHub Support. — [GitHub Docs: fiscal host](https://docs.github.com/en/sponsors/receiving-sponsorships-through-github-sponsors/using-a-fiscal-host-to-receive-github-sponsors-payouts)
- Sponsors pay by card (also via Patreon). "As of February 23, 2023, GitHub Sponsors does not support PayPal". One-time sponsorships stay publicly visible for one month. — [github/docs source: about-sponsorships-fees-and-taxes.md](https://github.com/github/docs/blob/main/content/sponsors/sponsoring-open-source-contributors/about-sponsorships-fees-and-taxes.md)

**Buy Me a Coffee**
- "We charge a 5% transaction fee, and creators keep 95% of the earnings"; "We don't charge a monthly fee". Supporters pay with "all major Credit Cards, Apple Pay, and Google Pay". Payouts are available from 10 USD after a moderation review, going via Stripe to the bank. — [BMC FAQ](https://help.buymeacoffee.com/en/articles/4539170-frequently-asked-questions)
- Processing costs: Stripe "2.9% + $0.30 per successful transaction", "a 0.5% fee for payout processing", "+1% for international (outside of the US) transaction", "+0.5% for subscription payments". Creators can let supporters cover the card fee. — [BMC: How to calculate charges](https://help.buymeacoffee.com/en/articles/8105744-how-to-calculate-charges-on-your-payment)
- **Payout countries:**
  - Stripe Standard Connect (46): includes the US, UK, EU states, Canada, Australia, Japan, Singapore, Hong Kong, Malaysia, Thailand, Mexico, Brazil and the United Arab Emirates.
  - Stripe Express (5): India, Israel, Philippines, South Korea, Türkiye.
  - Payouts are only offered "in countries supported by Stripe".
  
  — [BMC: Supported countries](https://help.buymeacoffee.com/en/articles/6258038-supported-countries-for-payouts-on-buy-me-a-coffee)
- The help centre has a "One-Time Supports" collection that covers "coffee prices", meaning a creator-set price per coffee. — [BMC help centre](https://help.buymeacoffee.com/en/collections/11027066-one-time-supports)

**Liberapay**
- "Liberapay does not take a cut of payments, the service is funded by the donations to its own account". Processors are Stripe (about 3% average) and PayPal (about 5.1%). "One-time donations aren't properly supported yet". Money "immediately goes to your Stripe or PayPal account". — [Liberapay FAQ](https://liberapay.com/about/faq)

**Open Source Collective / Open Collective**
- "Open Source Collective (OSC) charges a fixed 10% host fee on incoming funds". Processor fees (Stripe, PayPal, Wise) come on top. "Open Source Collective does not offer discounts." — [OSC: Fees](https://docs.oscollective.org/welcome-and-introduction-to-osc/fees.md)
- Eligibility: "We only host projects with active licenses". Projects must sit in organization repositories, not personal ones. Fiscal hosting suits multi-contributor projects. Projects expecting under 600 USD a year may be better elsewhere. Funds are held in USD. — [OSC: Is OSC right for me?](https://docs.oscollective.org/interested-in-joining-osc/is-osc-right-for-me.md)
- Collectives on the Open Collective platform are free with optional platform tips, or a 5% crowdfunding fee if tips are off. — [Open Collective pricing](https://opencollective.com/pricing)

**What comparable apps use** (FUNDING.yml and READMEs via GitHub API, 11 Dec 2026)
- IINA: GitHub Sponsors, Ko-fi, Liberapay. — [IINA FUNDING.yml](https://github.com/iina/iina/blob/develop/.github/FUNDING.yml)
- AltTab: GitHub Sponsors, Patreon, Ko-fi, PayPal. Its app strings include "Support this project". — [AltTab FUNDING.yml](https://github.com/lwouis/alt-tab-macos/blob/master/.github/FUNDING.yml), [AltTab Localizable.strings](https://github.com/lwouis/alt-tab-macos/blob/master/resources/l10n/en.lproj/Localizable.strings)
- Stats: GitHub Sponsors, Patreon, Ko-fi, PayPal. Its README leads with non-monetary help: "The best ways to support the project are reporting bugs, improving translations, and proposing ideas through issues." — [Stats FUNDING.yml](https://github.com/exelban/stats/blob/master/.github/FUNDING.yml), [Stats README](https://github.com/exelban/stats)
- Ice: GitHub Sponsors and Buy Me a Coffee badges in the README. — [Ice README](https://github.com/jordanbaird/Ice)
- Maccy: Buy Me a Coffee. — [Maccy FUNDING.yml](https://github.com/p0deje/Maccy/blob/master/.github/FUNDING.yml)
- Rectangle: GitHub Sponsors plus its own site. — [Rectangle funding.yml](https://github.com/rxhanson/Rectangle/blob/main/.github/funding.yml)

**App Store route:** tips through IAP are allowed (3.1.1). The Small Business Program commission is "15% on paid apps and Apple In-App Purchases" for developers with up to 1 million USD in proceeds. — [Apple Small Business Program](https://developer.apple.com/app-store/small-business-program/)

### Inferences
- **Fee arithmetic** (my calculation from the cited rates, assuming 5 USD per coffee):

  | Tier | Buy Me a Coffee nets (US card / non-US card) | GitHub Sponsors (personal) nets | App Store IAP at 15% nets (before tax) |
  |---|---|---|---|
  | 1 coffee (5 USD) | about 4.31 / 4.26 (about 14–15% lost, mostly the fixed 0.30) | 5.00 | about 4.25 |
  | 10 coffees (50 USD) | about 45.3 / 44.8 (about 9–10% lost) | 50.00 | about 42.50 |
  | 40 coffees (200 USD) | about 182 / 180 (about 9–10% lost) | 200.00 | about 170 |

- **Recommended stack:**
  - **Primary:** GitHub Sponsors, with one-time tiers named "1 coffee", "10 coffees" and "40 coffees".
  - **Secondary:** Buy Me a Coffee (or Ko-fi once its fees are confirmed) for supporters without GitHub accounts who want Apple Pay. Set its coffee price to the same unit.
  - **Skip at launch:** Liberapay (no one-time support) and Open Source Collective (10% fee, org-repo and multi-contributor expectations). Revisit Open Source Collective if there are several maintainers to pay or if transparency matters to sponsors.
- **Non-nagging in-app UX** (my opinion, informed by how the apps above do it; no maintainer blog posts could be retrieved):
  - **Where it lives:** an "About" window section, a menu item ("Buy Us a Coffee…" under the app menu or Help), and a "Support" pane in Settings showing the three tiers as buttons that open the web checkout.
  - **What it must not do:** no launch-time or mid-playback modals, no feature gating, no countdowns.
  - **One gentle prompt at most:** a single dismissible note, for example in the "What's New" sheet after the third update or after many hours of playback, stored locally, with "Don't show again".
  - **Thanks without tracking:** after a donation, show thanks via a local flag the user sets ("I've donated — hide reminders"). Don't verify donations, which would require accounts or tracking.
  - **App Store build:** the same pane, backed by StoreKit consumables.
- **Mention the costs truthfully** in the donate pane ("Every coffee goes to development time and the Apple Developer fee, 99 USD/yr"). This builds trust and matches what users of free apps expect.

### Gaps
- **Ko-fi:** fees, Gold pricing and payout rules could not be verified. ko-fi.com returned 403, and the web-search budget was exhausted. From memory, unverified: 0% platform fee on one-off donations, a fee on shop and memberships for free accounts, and payouts directly to PayPal or Stripe. Check before choosing.
- No 2025–2026 maintainer write-ups on donation conversion rates or UX could be retrieved, so the UX guidance above is opinion.
- Tax treatment of donations to an individual (income in the maintainer's jurisdiction, VAT/GST on digital "coffees" sold via BMC) was not researched **[LAWYER / accountant]**.

---

## 6. Open-source operations: CI runners, signing in CI, release automation, contribution policy, security, crash reporting, privacy; how successful Mac apps do it

### Takeaway
- **CI:**
  - GitHub-hosted macOS runners are free for public repos (standard sizes).
  - `macos-26` / `macos-latest` is arm64 macOS 26.7.2 with Xcode 26.6 as default (26.1.1–26.6 installed).
  - A new `xcode-27` label (macOS 27.0.1, Xcode 27.1) is generally available.
  - The free plan caps concurrent macOS jobs at 5 and each job at 6 hours.
- **Signing in CI:** a base64 .p12 goes into a temporary keychain. Notarize with `notarytool` (an App Store Connect API key is best). Keep the Sparkle EdDSA key as a secret. AltTab's pipeline is the most complete public example: semantic-release, codesign, notarize, appcast, then GitHub Release.
- **Contribution policy:** a CLA is unnecessary. MPL-2.0 already contains contributor copyright and patent grants (§2.1) and "any later version" (§10.2). Use a DCO sign-off enforced by a check.
- **Community and security:** Contributor Covenant 3.0, SECURITY.md plus GitHub private vulnerability reporting, and YAML issue forms.
- **Crash reporting and privacy:** keep crash reporting local-first and user-initiated so the App Store privacy label can stay "Data Not Collected". Leave Sparkle's system profiling off.

### Cited Findings
**Runners and limits**
- **Runner labels** — [runner-images README](https://github.com/actions/runner-images)
  - `macos-latest`, `macos-26`, `macos-26-xlarge`: macOS 26 arm64.
  - `macos-15`, `macos-15-xlarge`: macOS 15 arm64.
  - `xcode-27`, `xcode-27-xlarge`: arm64 image.
  - `macos-26-intel`, `macos-15-intel`: x64.
  - "only one major version of Xcode will be supported per macOS version", and "when a new patch version is released, the previous patch version will be replaced".
- **Image versions:**
  - macOS 26 arm64 image 20261130: "OS Version: macOS 26.7.2", Xcode 26.6 default, plus 26.5, 26.4.1, 26.3, 26.2 and 26.1.1. — [macos-26-arm64 image readme](https://github.com/actions/runner-images/blob/main/images/macos/macos-26-arm64-Readme.md)
  - xcode-27 image 20261123: "macOS 27.0.1", Xcode 27.1 default. The image readme announces "[macOS] Xcode 27 is now generally available" and "The default OpenSSL version will be updated from 3 to 4 on macOS 26 and Xcode 27". — [xcode-27 image readme](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md), [runner-images issue 15397](https://github.com/actions/runner-images/issues/15397)
- **Billing:** standard GitHub-hosted runners in public repositories are free. "Larger runners are billed for public repositories." Private-repo macOS is 0.062 USD/min. — [GitHub Docs: Actions billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions)
- **Limits:**
  - Free plan: 20 concurrent jobs, of which 5 macOS.
  - 6 hours per job; 35 days per workflow run.
  - Cache 10 GB per repo.
  - `GITHUB_TOKEN` API limit of 1,000 requests/hour per repo.
  
  — [GitHub Docs: Actions limits](https://docs.github.com/en/actions/reference/limits)

**Signing and notarization in CI**
- GitHub's guide:
  - Secrets: `BUILD_CERTIFICATE_BASE64`, `P12_PASSWORD`, `KEYCHAIN_PASSWORD` ("any new random string").
  - Create the keychain with `security create-keychain` and `set-keychain-settings -lut 21600`.
  - Import the .p12 with `security import … -f pkcs12`, then run `set-key-partition-list` and add it to the search list.
  - GitHub-hosted runners are destroyed after each job. Self-hosted runners need an `always()` cleanup step.
  
  — [GitHub Docs: Sign Xcode applications](https://docs.github.com/en/actions/how-tos/deploy/deploy-to-third-party-platforms/sign-xcode-applications)
- `notarytool` replaces altool (uploads from altool stopped 1 Nov 2023). — [Apple: Notarizing macOS software](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)

**How comparable apps release** (GitHub API and workflow files, 11 Dec 2026)
- **AltTab (GPL-3.0)**
  - Workflow `ci_cd.yml` runs on `runs-on: xcode-27`.
  - Signing: `scripts/codesign/setup_ci_master.sh` with secret `APPLE_P12_CERTIFICATE`.
  - Notarization: `package_and_notarize_release.sh` with `APPLE_ID`, `APPLE_PASSWORD` and `APPLE_TEAM_ID`.
  - Appcast: `update_appcast.sh` with `SPARKLE_ED_PRIVATE_KEY`, then `npx semantic-release`, then `softprops/action-gh-release` uploading the zip. `appcast.xml` is committed in the repo.
  - Latest release v11.11.0 (3 Dec 2026) ships `AltTab-11.11.0.zip` plus dSYM zips.
  - The repo also contains `CLAUDE.md` and `.claude/` (AI-agent guidance).
  
  — [AltTab ci_cd.yml](https://github.com/lwouis/alt-tab-macos/blob/master/.github/workflows/ci_cd.yml)
- **Stats (MIT)**
  - `release.yaml` on `macos-latest` imports the cert via `Apple-Actions/import-codesign-certs@v7` (secret `DISTRIBUTION_CERTIFICATE`).
  - Archives and exports with `xcodebuild`, runs `xcrun notarytool submit … --apple-id … --team-id … --password` (app-specific password), and verifies signatures.
  - Builds the DMG with `create-dmg/create-dmg`, then runs `gh release create`.
  - There is a manual "Build and sign only" option. Stats uses its own updater, not Sparkle.
  
  — [Stats release.yaml](https://github.com/exelban/stats/blob/master/.github/workflows/release.yaml)
- **Rectangle:** CI on `xcode-27` builds with `CODE_SIGN_IDENTITY: "-"` (ad hoc) to validate PRs. Releases (DMG, PKG, ZIP and Sparkle `.delta` files) are on GitHub Releases, and the appcast is at `https://rectangleapp.com/downloads/updates.xml`. — [Rectangle build.yml](https://github.com/rxhanson/Rectangle/blob/main/.github/workflows/build.yml), [Rectangle Info.plist](https://github.com/rxhanson/Rectangle/blob/main/Rectangle/Info.plist)
- **Appcast hosting elsewhere** — [IINA Info.plist](https://github.com/iina/iina/blob/develop/iina/Info.plist), [Maccy Info.plist](https://github.com/p0deje/Maccy/blob/master/Maccy/Info.plist), [Ice Info.plist](https://github.com/jordanbaird/Ice/blob/main/Ice/Info.plist)
  - IINA: `https://www.iina.io/appcast.xml`.
  - Maccy: `https://raw.githubusercontent.com/p0deje/Maccy/master/appcast.xml` (no workflows, so manual releases).
  - Ice: `https://jordanbaird.github.io/ice-releases/appcast.xml` (GitHub Pages).
  - Ice's latest release is 0.11.12 from 29 Oct 2024, a reminder of single-maintainer risk.
- **Community files present** (repo root and `.github`; same API query):
  - Rectangle: CODE_OF_CONDUCT, CONTRIBUTING, SECURITY.
  - IINA: CONTRIBUTING plus a YAML bug-report form.
  - Ice: CODE_OF_CONDUCT plus YAML forms and `config.yml`.
  - Stats and Maccy: YAML issue forms plus `config.yml`.
  - AltTab: markdown templates.

**Contribution policy**
- DCO 1.1 (Linux Foundation, 2004/2006) has four certifications, (a)–(d): you wrote it or have the right to submit it under the indicated licence, and the contribution and sign-off record are public. — [developercertificate.org](https://developercertificate.org/)
- GitHub's "Require contributors to sign off on web-based commits" setting auto-signs web commits. However, "Compulsory commit signoffs only apply to commits made via the web interface". Command-line commits need `--signoff`, so enforcement needs a separate check. — [GitHub Docs: commit signoff policy](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/managing-repository-settings/managing-the-commit-signoff-policy-for-your-repository)
- (opinion) CLAs suit projects with litigation risk or relicensing plans but add friction and admin. DCOs minimise barriers, and Chef and GitLab switched to DCO in 2016–17. — [Opensource.com, Ben Cotton, 9 Mar 2018](https://opensource.com/article/18/3/cla-vs-dco-whats-difference) **[DATED 2018]**
- MPL-2.0 itself has each Contributor grant copyright and patent licences (§2.1) and lets recipients use "any subsequent version published by the license steward" (§10.2). — [MPL 2.0 text](https://www.mozilla.org/en-US/MPL/2.0/)

**Conduct and security**
- The Contributor Covenant site lists 3.0 as the "Latest Version" and provides an adoption builder (40+ languages, reporting contact, enforcement policy). The GitHub repo's latest tagged release is still 2.1 (2021). — [contributor-covenant.org](https://www.contributor-covenant.org/), [GitHub API: contributor_covenant releases](https://github.com/EthicalSource/contributor_covenant/releases)
- **Private vulnerability reporting:** reporters get a "Report a vulnerability" form. Enable it under Settings → Advanced Security. The form can be customised with `.github/VULNERABILITY_REPORT.yml`. — [GitHub Docs: private vulnerability reporting](https://docs.github.com/en/code-security/security-advisories/working-with-repository-security-advisories/configuring-private-vulnerability-reporting-for-a-repository)

**Crash reporting and privacy**
- **MetricKit:** `MXCrashDiagnostic` (call stack tree, exception type and code, signal, termination reason) is available on macOS 12.0+. The class is marked deprecated in 27.3 in favour of a newer crash-diagnostic API (the page is inconsistent on the replacement's name). — [Apple: MXCrashDiagnostic](https://developer.apple.com/documentation/metrickit/mxcrashdiagnostic)
- **Third-party options:** [sentry-cocoa](https://github.com/getsentry/sentry-cocoa) (MIT; supports macOS) and [microsoft/plcrashreporter](https://github.com/microsoft/plcrashreporter) ("Reliable, open-source crash reporting for iOS, macOS and tvOS"; last pushed Feb 2026).
- **App Store privacy labels** — [Apple: App privacy details](https://developer.apple.com/app-store/app-privacy-details/)
  - "'Collect' refers to transmitting data off the device…". "Data that is processed only on device is not 'collected' and does not need to be disclosed".
  - Diagnostics categories: "Crash Data", "Performance Data", "Other Diagnostic Data".
  - Optional disclosure requires all criteria, including that the user "affirmatively chooses to provide the data for collection each time" with their name shown in the form. "Data collected on an ongoing basis after an initial request for permission must be disclosed."
- **Sparkle system profiling:** it sends macOS version, CPU, Mac model, cores, RAM, app name and version and preferred language as GET parameters, once a week. It is enabled only by adding `SUEnableSystemProfiling` = YES, and Sparkle 2 can restrict keys. — [Sparkle: System Profiling](https://sparkle-project.org/documentation/system-profiling/)
- 5.1.1 requires a privacy policy link in App Store Connect and in the app, covering what is collected, third-party sharing, and retention and deletion. — [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)

### Inferences
- **Crash reporting without tracking:**
  - Capture Rust panics (`std::panic::set_hook`) and MetricKit crash diagnostics locally.
  - On next launch, offer "The app quit unexpectedly — View report / Copy / Open GitHub issue". The issue is prefilled with the report text, which the user reviews.
  - Nothing is transmitted by the app, so the App Store label can stay "Data Not Collected" and the direct build needs no consent flow.
  - An automatic uploader (Sentry, opt-in once) would make Crash Data "collected" on an ongoing basis. It must then be disclosed, and file paths and names must be scrubbed.
- **Update checks:** these reveal IP address and app version to the appcast host (GitHub). Say so in the privacy policy, and keep system profiling off.
- **No CLA:** MPL §2.1 and §10.2 already cover inbound licensing and future relicensing to newer MPL versions. Add DCO sign-off plus a DCO status check (GitHub app or action) and GitHub's web sign-off setting.
- **Concurrency:** five concurrent macOS jobs is ample for a solo or small project. Cache FFmpeg and dependency builds keyed by version and configure-flag hash to stay well under the 6-hour job limit.

### Gaps
- The Contributor Covenant 3.0 release date and changelog could not be fetched (the version page didn't render).
- No primary source found for GitHub's DCO app or action options as of 2026.
- No 2026 maintainer posts on release cadence or community practices were retrievable (search budget exhausted). The examples above come from repository contents only.
- Whether artifact-storage limits apply to public repos was not confirmed. The limits page lists per-plan storage without distinguishing public and private.

---

## Implications for a new Mac player

### A. Compliance checklist (do before the first public build)
1. **FFmpeg build is LGPL-only.**
   - Configure with `--enable-shared --disable-static`, never `--enable-gpl`, `--enable-nonfree` or `--enable-version3`.
   - Enable only the demuxers, decoders, parsers, filters and protocols the player needs.
   - CI fails if the configure line contains those flags or if `avcodec_license()` ≠ "LGPL version 2.1 or later" (sec. 1, [ffmpeg.org/legal](https://ffmpeg.org/legal.html), [LICENSE.md](https://raw.githubusercontent.com/FFmpeg/FFmpeg/master/LICENSE.md)).
2. **No GPL add-ons:** not x264, x265, xvid, rubberband, vidstab, frei0r or libcdio, and not GPL filters such as `pullup`, `hqdn3d`, `pp7` or `spp`. Use `bwdif`/`yadif`, `atempo`, and VideoToolbox/Metal paths. Keep mpv out unless it is built `-Dgpl=false`, which mpv says "does not in itself create a LGPLv2.1+ license grant" ([mpv Copyright](https://github.com/mpv-player/mpv/blob/master/Copyright)).
3. **Dynamic LGPL libraries** (FFmpeg, libplacebo, FriBidi) as `.dylib`s in `Contents/Frameworks`. Permissive libraries (dav1d, libass, HarfBuzz, FreeType under FTL) can be linked any way.
4. **Corresponding source on the same GitHub Release as each binary:** FFmpeg source tarball, patches, configure line (`ffmpeg-configure.txt`), and build scripts for every LGPL component. The app's own MPL source is tagged at the same commit (FFmpeg checklist: same server; LGPL §6(a)/(d)).
5. **Notices:**
   - An "Acknowledgements" window and `THIRD-PARTY-NOTICES` with full licence texts (LGPL-2.1, ISC, BSD-2, MIT, FTL credit, Sparkle MIT).
   - The About box says "Uses FFmpeg under the LGPLv2.1 — source: <link>".
   - The download page carries the same notice.
   - Never misspell "FFmpeg".
6. **MPL hygiene:** an SPDX `MPL-2.0` header in every source file. Don't add Exhibit B. The README/About states where the source is.
7. **No anti-reverse-engineering terms anywhere.** For the App Store, rely on the standard EULA's open-source carve-out or supply a custom EULA that preserves MPL/LGPL rights **[LAWYER]**.
8. **Patents:**
   - VideoToolbox/AudioToolbox first for H.264 and HEVC.
   - Decide with counsel whether to ship FFmpeg's software HEVC and H.264 decoders as fallback (the VLC, IINA and mpv practice) or disable them.
   - Record the decision in a `LEGAL.md` **[LAWYER]**.
9. **Trademarks:**
   - Format names only as descriptive plain text. No Dolby or DTS logos, and no "certified" or "official" wording.
   - Add a trademark acknowledgement line.
   - Check your own app name for conflicts before launch (not researched here) **[LAWYER]**.
10. **Privacy:**
    - No analytics SDKs. `SUEnableSystemProfiling` off.
    - Crash reports local and user-initiated.
    - Publish a one-page privacy policy (no accounts, no tracking, what update checks reveal, donation processors' own policies apply, contact address).
    - Link it in the app and in App Store Connect (5.1.1).

### B. Recommended release pipeline (GitHub Actions)
- **PR workflow** (`pull_request`, `macos-26`, Xcode pinned via `xcode-select`):
  - Build the Rust engine (`aarch64-apple-darwin`) and the app with ad-hoc signing (`CODE_SIGN_IDENTITY=-`, as Rectangle does).
  - Run tests and the licence audit (FFmpeg flags; crate and package licence allow-list).
  - No secrets are exposed to fork PRs.
- **Release workflow** (tag `v*` or manual dispatch; job in a protected `release` environment holding the secrets):
  1. Restore or build cached FFmpeg, dav1d, libass and libplacebo (keyed by versions and configure hash). Build the engine and `xcodebuild archive`, then export with the Developer ID Application identity and hardened runtime (`-o runtime`, secure timestamp). Sign Sparkle's XPC services individually, never with `--deep`.
  2. Import the cert into a temporary keychain (GitHub's recipe or `Apple-Actions/import-codesign-certs`).
  3. Build the DMG (APFS + lzfse, using `create-dmg` or `dmgbuild`) and sign the DMG.
  4. Run `xcrun notarytool submit --wait` with an App Store Connect API key (`.p8`, key ID, issuer ID as secrets), then `xcrun stapler staple` and `spctl -a -vv` / `codesign --verify --strict` checks.
  5. Run `generate_appcast` with `--ed-key-file` (from `SPARKLE_ED_PRIVATE_KEY`), `--download-url-prefix https://github.com/<org>/<repo>/releases/download/vX.Y.Z/`, `--channel beta` for pre-releases, `--phased-rollout-interval 86400` for stable, and deltas enabled. Enable `SURequireSignedFeed`.
  6. Create the GitHub Release with the DMG, the Sparkle ZIP or DMG, `.delta` files, the FFmpeg source tarball plus configure log, `THIRD-PARTY-NOTICES`, an SBOM and SHA-256 checksums. Publish `appcast.xml` to GitHub Pages (a stable URL, avoiding raw.githubusercontent caching), as Ice does.
  7. Post-release: bump the Homebrew cask once notable (`auto_updates true`, `livecheck strategy :sparkle`, `depends_on macos: ">= :tahoe"`, `zap`). Announce.
- **Secrets inventory:**
  - Developer ID `.p12` (base64) plus password.
  - Keychain password.
  - ASC API key (`.p8`), key ID and issuer ID.
  - Sparkle EdDSA private key.
  
  Keep offline backups of the Developer ID cert and the Sparkle key. Losing the Sparkle key strands existing users.
- **App Store flavour** (later): the same repo with an `AppStore` configuration (Sparkle excluded, StoreKit coffees, Mac App Distribution cert), uploaded via `xcodebuild -exportArchive` or `altool`-free Transporter / App Store Connect API.

### C. Donation setup recommendation
- **Primary:** GitHub Sponsors (personal account, 0% fees) with one-time tiers "1 coffee", "10 coffees" and "40 coffees" (e.g., 5 / 50 / 200 USD, or a 3 USD coffee), plus an optional monthly "coffee a month". Add `.github/FUNDING.yml` (`github:` plus `buy_me_a_coffee:` or `ko_fi:`).
- **Secondary:** Buy Me a Coffee for Apple Pay and card donors without GitHub. Set the coffee price to the same unit and consider "supporter covers fees". Confirm Ko-fi's current fees before picking it over BMC.
- **Later, if needed:** Open Source Collective once there are several maintainers or expenses to reimburse (10% host fee, org repo). Liberapay only for recurring supporters.
- **App Store:** three consumable IAPs mirroring the tiers. In the US storefront an external link is currently permitted, but elsewhere it is not (3.1.1(a)).
- **UX:**
  - Support pane in Settings, an About window section, and a "Buy Us a Coffee…" menu item.
  - At most one dismissible, non-modal mention after a meaningful milestone.
  - Never at launch or during playback, never gating features.
  - The "I've donated" toggle hides mentions, with no verification or tracking.
- **Paperwork:** check personal tax and reporting obligations for donation income in your jurisdiction **[accountant]**. Payout availability is good in most regions: GitHub Sponsors covers 103 regions and BMC/Stripe 51 countries, both including e.g. India and the UAE.

### D. Project-operations defaults
- **Repo files:**
  - `LICENSE` (MPL-2.0), `THIRD-PARTY-NOTICES`, `README` (download, Homebrew, build-from-source, donate).
  - `CONTRIBUTING.md`: build steps including the FFmpeg build, code style, DCO sign-off, and the rule "no GPL dependencies".
  - `CODE_OF_CONDUCT.md`: Contributor Covenant 3.0 with a project email.
  - `SECURITY.md` (supported versions, response time) plus GitHub private vulnerability reporting enabled.
  - `.github/ISSUE_TEMPLATE/*.yml` forms: bug report with macOS version, chip, app version, `ffprobe`/MediaInfo output and a crash report. Also feature request and `config.yml` routing questions to Discussions.
  - `PULL_REQUEST_TEMPLATE.md`, `FUNDING.yml`, `LEGAL.md` (codec and trademark policy), `PRIVACY.md`.
- **Policy:** DCO (not CLA), enforced by a status check plus GitHub's web sign-off setting. MPL §2.1/§10.2 make a CLA unnecessary.
- **Branching and versioning:** `main` always releasable. SemVer tags. Sparkle `beta` channel for pre-releases. Stable releases phased over 7 days. `<sparkle:criticalUpdate>` reserved for security fixes.
- **Bus factor:** add a second maintainer with release rights early, document the release runbook, and escrow signing material securely. Ice's 2024-stalled releases show the single-maintainer risk.
- **Telemetry:** none. Crash reports local and user-sent. Update checks are the only automatic network traffic, and they are disclosed in `PRIVACY.md`.
- **AI-assisted contribution policy** (optional): AltTab ships `CLAUDE.md` and `.claude/`. If you accept AI-assisted PRs, state the expectation that the human submitter takes DCO responsibility for them.
