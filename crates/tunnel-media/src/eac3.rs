//! Reads Dolby Digital Plus (E-AC-3) frame headers. Tunnel hands E-AC-3 to
//! Apple compressed, and its FFmpeg has no E-AC-3 decoder, so the channel
//! layout FFmpeg guesses can be wrong (a 7.1 stream showed as 4.0). The
//! headers say exactly: the independent substream's channels, the extra
//! channels of its dependent substreams, and whether the stream carries
//! Dolby Atmos (joint object coding, flagged in the additional bitstream
//! information). From them Tunnel builds the `dec3` box that MP4 files carry
//! (ETSI TS 102 366 Annex F), which tells Apple's decoder the same.
//! Written from ETSI TS 102 366 Annex E.

use crate::bits::Bits;

/// What the headers of one E-AC-3 packet say.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Eac3Info {
    pub sample_rate: u32,
    pub channels: u32,
    /// FFmpeg's channel bits (the same as Core Audio's channel bitmap).
    pub channel_mask: u64,
    /// Dolby Atmos (joint object coding) is present.
    pub atmos: bool,
    /// Dolby's complexity index for the Atmos objects (0 without Atmos).
    pub atmos_complexity: u8,
    /// An EC3SpecificBox payload describing the stream, for Apple's decoder.
    pub dec3: Vec<u8>,
}

/// One syncframe's header fields that matter here.
#[derive(Debug, Clone, Copy)]
struct Frame {
    stream_type: u8,
    substream_id: u8,
    size: usize,
    fscod: u8,
    blocks: u32,
    sample_rate: u32,
    acmod: u8,
    lfe: bool,
    bsid: u8,
    bsmod: u8,
    chanmap: Option<u16>,
    extension_type_a: bool,
    complexity: u8,
}

// FFmpeg channel bits.
const FL: u64 = 0x1;
const FR: u64 = 0x2;
const FC: u64 = 0x4;
const LFE: u64 = 0x8;
const BL: u64 = 0x10;
const BR: u64 = 0x20;
const FLC: u64 = 0x40;
const FRC: u64 = 0x80;
const BC: u64 = 0x100;
const SL: u64 = 0x200;
const SR: u64 = 0x400;
const TC: u64 = 0x800;
const TFL: u64 = 0x1000;
const TFC: u64 = 0x2000;
const TFR: u64 = 0x4000;
const WL: u64 = 0x8000_0000;
const WR: u64 = 0x1_0000_0000;
const SDL: u64 = 0x2_0000_0000;
const SDR: u64 = 0x4_0000_0000;
const LFE2: u64 = 0x8_0000_0000;
const TSL: u64 = 0x10_0000_0000;
const TSR: u64 = 0x20_0000_0000;

/// The channels of each audio coding mode (acmod), as FFmpeg names them.
fn acmod_mask(acmod: u8) -> u64 {
    match acmod {
        0 => FL | FR, // dual mono
        1 => FC,
        2 => FL | FR,
        3 => FL | FR | FC,
        4 => FL | FR | BC,
        5 => FL | FR | FC | BC,
        6 => FL | FR | SL | SR,
        _ => FL | FR | FC | SL | SR,
    }
}

/// The custom channel map of a dependent substream: 16 bits, the first (most
/// significant) being left (ETSI TS 102 366 Table E.1.4).
fn chanmap_mask(chanmap: u16) -> u64 {
    const LOCATIONS: [u64; 15] = [
        FL,
        FC,
        FR,
        SL,
        SR,
        FLC | FRC,
        BL | BR,
        BC,
        TC,
        SDL | SDR,
        WL | WR,
        TFL | TFR,
        TFC,
        TSL | TSR,
        LFE2,
    ];
    LOCATIONS
        .iter()
        .enumerate()
        .filter(|(i, _)| chanmap & (0x8000 >> i) != 0)
        .fold(0, |mask, (_, bits)| mask | bits)
}

/// The dec3 `chan_loc` field: which channel pairs a dependent substream adds.
/// Bits 0 to 7 (counting from the least significant) are Lc/Rc, Lrs/Rrs, Cs,
/// Ts, Lsd/Rsd, Lw/Rw, Vhl/Vhr and Vhc (custom channel map positions 5 to 12),
/// and bit 8 is LFE2 (position 14); Lts/Rts (position 13) has no bit.
fn chan_loc(chanmap: u16) -> u16 {
    let mut loc = 0u16;
    for (bit, position) in (5..=12).chain(std::iter::once(14)).enumerate() {
        if chanmap & (0x8000 >> position) != 0 {
            loc |= 1 << bit;
        }
    }
    loc
}

/// Parses the header of the syncframe at the start of `data`: E-AC-3, or an
/// AC-3 frame (the 5.1 core Blu-ray-style Dolby Digital Plus 7.1 builds on).
fn parse_frame(data: &[u8]) -> Option<Frame> {
    if data.len() < 6 || data[0] != 0x0B || data[1] != 0x77 {
        return None;
    }
    // bsid sits at the same place in both headers: 10 or less is AC-3.
    if data[5] >> 3 <= 10 {
        return parse_ac3_frame(data);
    }
    let mut r = Bits::new(&data[2..]);
    let stream_type = r.bits(2)? as u8;
    let substream_id = r.bits(3)? as u8;
    let size = (r.bits(11)? as usize + 1) * 2;
    let fscod = r.bits(2)? as u8;
    let (blocks, sample_rate) = if fscod == 3 {
        let fscod2 = r.bits(2)?;
        (6, [24_000, 22_050, 16_000].get(fscod2 as usize).copied()?)
    } else {
        let numblkscod = r.bits(2)?;
        (
            [1, 2, 3, 6][numblkscod as usize],
            [48_000, 44_100, 32_000][fscod as usize],
        )
    };
    let acmod = r.bits(3)? as u8;
    let lfe = r.bit()?;
    let bsid = r.bits(5)? as u8;
    if !(11..=16).contains(&bsid) {
        return None; // AC-3, not E-AC-3
    }
    r.skip(5)?; // dialnorm
    if r.bit()? {
        r.skip(8)?; // compr
    }
    if acmod == 0 {
        r.skip(5)?; // dialnorm2
        if r.bit()? {
            r.skip(8)?; // compr2
        }
    }
    let chanmap = if stream_type == 1 && r.bit()? {
        Some(r.bits(16)? as u16)
    } else {
        None
    };
    if r.bit()? {
        // mixing metadata
        if acmod > 2 {
            r.skip(2)?; // dmixmod
        }
        if acmod & 1 == 1 && acmod > 2 {
            r.skip(6)?; // ltrtcmixlev, lorocmixlev
        }
        if acmod & 4 != 0 {
            r.skip(6)?; // ltrtsurmixlev, lorosurmixlev
        }
        if lfe && r.bit()? {
            r.skip(5)?; // lfemixlevcod
        }
        if stream_type == 0 {
            if r.bit()? {
                r.skip(6)?; // pgmscl
            }
            if acmod == 0 && r.bit()? {
                r.skip(6)?; // pgmscl2
            }
            if r.bit()? {
                r.skip(6)?; // extpgmscl
            }
            match r.bits(2)? {
                1 => r.skip(5)?, // premixcmpsel, drcsrc, premixcmpscl
                2 => r.skip(12)?,
                3 => {
                    let length = r.bits(5)? as usize;
                    r.skip((length + 2) * 8)?;
                }
                _ => {}
            }
            if acmod < 2 {
                if r.bit()? {
                    r.skip(14)?; // panmean, paninfo
                }
                if acmod == 0 && r.bit()? {
                    r.skip(14)?; // panmean2, paninfo2
                }
            }
            if r.bit()? {
                // frame mixing configuration
                if blocks == 1 {
                    r.skip(5)?;
                } else {
                    for _ in 0..blocks {
                        if r.bit()? {
                            r.skip(5)?;
                        }
                    }
                }
            }
        }
    }
    let mut bsmod = 0;
    if r.bit()? {
        // informational metadata
        bsmod = r.bits(3)? as u8;
        r.skip(2)?; // copyrightb, origbs
        if acmod == 2 {
            r.skip(4)?; // dsurmod, dheadphonmod
        }
        if acmod >= 6 {
            r.skip(2)?; // dsurexmod
        }
        if r.bit()? {
            r.skip(8)?; // mixlevel, roomtyp, adconvtyp
        }
        if acmod == 0 && r.bit()? {
            r.skip(8)?; // mixlevel2, roomtyp2, adconvtyp2
        }
        if fscod < 3 {
            r.skip(1)?; // sourcefscod
        }
    }
    if stream_type == 0 && blocks != 6 {
        r.skip(1)?; // convsync
    }
    if stream_type == 2 && (blocks == 6 || r.bit()?) {
        r.skip(6)?; // frmsizecod
    }
    let (mut extension_type_a, mut complexity) = (false, 0);
    if r.bit()? {
        // additional bitstream information: the first byte's lowest bit is
        // flag_ec3_extension_type_a (Atmos), followed by its complexity index.
        let length = r.bits(6)? as usize + 1;
        r.skip(7)?;
        extension_type_a = r.bit()?;
        if extension_type_a && length >= 2 {
            complexity = r.bits(8)? as u8;
        }
    }
    Some(Frame {
        stream_type,
        substream_id,
        size,
        fscod,
        blocks,
        sample_rate,
        acmod,
        lfe,
        bsid,
        bsmod,
        chanmap,
        extension_type_a,
        complexity,
    })
}

/// An AC-3 syncframe header (ETSI TS 102 366 section 5.3): always 6 blocks.
fn parse_ac3_frame(data: &[u8]) -> Option<Frame> {
    const KBPS: [usize; 19] = [
        32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 384, 448, 512, 576, 640,
    ];
    let mut r = Bits::new(&data[4..]); // after the syncword and crc1
    let fscod = r.bits(2)? as u8;
    let frmsizecod = r.bits(6)? as usize;
    let kbps = *KBPS.get(frmsizecod >> 1)?;
    let (words, sample_rate) = match fscod {
        0 => (kbps * 2, 48_000),
        1 => (kbps * 1000 * 1536 / 44_100 / 16 + (frmsizecod & 1), 44_100),
        2 => (kbps * 3, 32_000),
        _ => return None,
    };
    let bsid = r.bits(5)? as u8;
    let bsmod = r.bits(3)? as u8;
    let acmod = r.bits(3)? as u8;
    if acmod & 1 == 1 && acmod != 1 {
        r.skip(2)?; // cmixlev
    }
    if acmod & 4 != 0 {
        r.skip(2)?; // surmixlev
    }
    if acmod == 2 {
        r.skip(2)?; // dsurmod
    }
    let lfe = r.bit()?;
    Some(Frame {
        stream_type: 0,
        substream_id: 0,
        size: words * 2,
        fscod,
        blocks: 6,
        sample_rate,
        acmod,
        lfe,
        bsid,
        bsmod,
        chanmap: None,
        extension_type_a: false,
        complexity: 0,
    })
}

/// Describes an E-AC-3 packet (one access unit: an independent substream,
/// E-AC-3 or AC-3, and any dependent ones). `None` if it isn't one.
pub fn describe(packet: &[u8]) -> Option<Eac3Info> {
    let mut frames = Vec::new();
    let mut rest = packet;
    while let Some(frame) = parse_frame(rest) {
        if frame.size > rest.len() {
            break;
        }
        rest = &rest[frame.size..];
        frames.push(frame);
    }
    let main = *frames
        .iter()
        .find(|f| f.stream_type != 1 && f.substream_id == 0)?;
    let dependents: Vec<&Frame> = frames
        .iter()
        .filter(|f| f.stream_type == 1 && f.substream_id < 8)
        .collect();

    let atmos = frames.iter().find(|f| f.extension_type_a).copied();
    let mut mask = acmod_mask(main.acmod) | if main.lfe { LFE } else { 0 };
    let mut loc = 0u16;
    for d in &dependents {
        if let Some(chanmap) = d.chanmap {
            mask |= chanmap_mask(chanmap);
            loc |= chan_loc(chanmap);
        } else if d.lfe {
            mask |= LFE;
        }
    }
    // Back surrounds plus sides: FFmpeg calls that 7.1 (sides SL/SR, backs BL/BR).
    let channels = mask.count_ones();

    // data_rate in kbit/s for all the substreams of one access unit.
    let bits: usize = frames.iter().map(|f| f.size * 8).sum();
    let seconds = f64::from(main.blocks * 256) / f64::from(main.sample_rate);
    let data_rate = ((bits as f64 / seconds) / 1000.0).round() as u32;

    let mut dec3 = Vec::with_capacity(8);
    let push = |value: u32, count: u32, acc: &mut (u64, u32)| {
        acc.0 = (acc.0 << count) | u64::from(value & ((1 << count) - 1));
        acc.1 += count;
    };
    let mut acc = (0u64, 0u32);
    push(data_rate.min(8191), 13, &mut acc);
    push(0, 3, &mut acc); // num_ind_sub - 1: one independent substream
    push(u32::from(main.fscod.min(2)), 2, &mut acc);
    push(u32::from(main.bsid), 5, &mut acc);
    push(0, 1, &mut acc); // reserved
    push(0, 1, &mut acc); // asvc
    push(u32::from(main.bsmod), 3, &mut acc);
    push(u32::from(main.acmod), 3, &mut acc);
    push(u32::from(main.lfe), 1, &mut acc);
    push(0, 3, &mut acc); // reserved
    push(dependents.len().min(15) as u32, 4, &mut acc);
    if dependents.is_empty() {
        push(0, 1, &mut acc); // reserved
    } else {
        push(u32::from(loc), 9, &mut acc);
    }
    if let Some(f) = atmos {
        push(0, 7, &mut acc); // reserved
        push(1, 1, &mut acc); // flag_ec3_extension_type_a
        push(u32::from(f.complexity), 8, &mut acc);
    }
    let bytes = acc.1.div_ceil(8);
    let value = acc.0 << (bytes * 8 - acc.1);
    for i in (0..bytes).rev() {
        dec3.push((value >> (i * 8)) as u8);
    }

    Some(Eac3Info {
        sample_rate: main.sample_rate,
        channels,
        channel_mask: mask,
        atmos: atmos.is_some(),
        atmos_complexity: atmos.map_or(0, |f| f.complexity),
        dec3,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn custom_channel_map_positions() {
        // Lrs/Rrs pair only (custom position 6).
        assert_eq!(chanmap_mask(0x8000 >> 6), BL | BR);
        assert_eq!(chan_loc(0x8000 >> 6), 0x002);
        assert_eq!(chanmap_mask(0x8000 >> 14), LFE2);
        assert_eq!(chan_loc(0x8000 >> 14), 0x100);
    }

    #[test]
    fn acmod_layouts() {
        assert_eq!(acmod_mask(7) | LFE, 0x60F, "3/2 + LFE is 5.1 (side)");
        assert_eq!(acmod_mask(2), FL | FR);
    }
}
