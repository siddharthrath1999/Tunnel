//! Small H.264 helpers: the fields of the sequence and picture parameter sets
//! and of slice headers that describe a stream to Apple, and the `avcC` record
//! Apple wants them in. Decoding is Apple's job.

use crate::bits::Bits;
use crate::hevc::{VuiColour, unescape};

/// H.264 NAL unit types the engine looks at.
pub mod nal {
    pub const SLICE: u8 = 1;
    pub const IDR: u8 = 5;
    pub const SPS: u8 = 7;
    pub const PPS: u8 = 8;
    pub const DELIMITER: u8 = 9;
    pub const FILLER: u8 = 12;
}

/// The type of a NAL unit, from its one-byte header.
pub fn nal_type(unit: &[u8]) -> Option<u8> {
    unit.first().map(|b| b & 0x1F)
}

/// What Tunnel reads from a sequence parameter set.
#[derive(Debug, Clone, PartialEq)]
pub struct Sps {
    pub id: u32,
    pub profile: u8,
    pub chroma_format: u32,
    pub bit_depth_luma: u8,
    pub bit_depth_chroma: u8,
    /// The picture's size once its cropping is applied.
    pub width: i32,
    pub height: i32,
    pub sample_aspect_ratio: Option<(i32, i32)>,
    pub colour: VuiColour,
    separate_colour_planes: bool,
    frame_num_bits: u32,
    /// How pictures are ordered: 0 spells the order out in each slice, 2 means
    /// they're shown in the order they're stored.
    pub order_type: u32,
    order_bits: u32,
    /// Only whole frames: no interlaced fields.
    pub frames_only: bool,
    /// How many pictures can be stored before one that's shown ahead of them.
    pub reorder: u32,
}

/// Profiles whose parameter sets carry the chroma format and bit depths.
fn has_chroma_format(profile: u8) -> bool {
    matches!(
        profile,
        100 | 110 | 122 | 244 | 44 | 83 | 86 | 118 | 128 | 138 | 139 | 134 | 135
    )
}

/// Reads an SPS NAL unit (with its one-byte header). `None` if it isn't one or
/// can't be parsed.
pub fn parse_sps(unit: &[u8]) -> Option<Sps> {
    if nal_type(unit)? != nal::SPS {
        return None;
    }
    let rbsp = unescape(unit.get(1..)?);
    let mut r = Bits::new(&rbsp);
    let profile = r.bits(8)? as u8;
    r.skip(8)?; // constraint flags
    let level = r.bits(8)?;
    let id = r.ue()?;
    if id > 31 {
        return None;
    }
    let (mut chroma_format, mut separate_colour_planes) = (1, false);
    let (mut bit_depth_luma, mut bit_depth_chroma) = (8, 8);
    if has_chroma_format(profile) {
        chroma_format = r.ue()?;
        if chroma_format > 3 {
            return None;
        }
        if chroma_format == 3 {
            separate_colour_planes = r.bit()?;
        }
        bit_depth_luma = u8::try_from(r.ue()?.checked_add(8)?).ok()?;
        bit_depth_chroma = u8::try_from(r.ue()?.checked_add(8)?).ok()?;
        r.skip(1)?; // qpprime_y_zero_transform_bypass_flag
        if r.bit()? {
            for list in 0..if chroma_format == 3 { 12 } else { 8 } {
                if r.bit()? {
                    scaling_list(&mut r, if list < 6 { 16 } else { 64 })?;
                }
            }
        }
    }
    let frame_num_bits = r.ue()?.checked_add(4)?;
    let order_type = r.ue()?;
    let mut order_bits = 0;
    match order_type {
        0 => order_bits = r.ue()?.checked_add(4)?,
        1 => {
            r.skip(1)?; // delta_pic_order_always_zero_flag
            r.se()?; // offset_for_non_ref_pic
            r.se()?; // offset_for_top_to_bottom_field
            let cycle = r.ue()?;
            if cycle > 255 {
                return None;
            }
            for _ in 0..cycle {
                r.se()?;
            }
        }
        2 => {}
        _ => return None,
    }
    if frame_num_bits > 16 || order_bits > 16 {
        return None;
    }
    r.ue()?; // max_num_ref_frames
    r.skip(1)?; // gaps_in_frame_num_value_allowed_flag
    let columns = i32::try_from(r.ue()?.checked_add(1)?).ok()?;
    let rows = i32::try_from(r.ue()?.checked_add(1)?).ok()?;
    let frames_only = r.bit()?;
    if !frames_only {
        r.skip(1)?; // mb_adaptive_frame_field_flag
    }
    r.skip(1)?; // direct_8x8_inference_flag
    let field = if frames_only { 1 } else { 2 };
    let mut width = columns.checked_mul(16)?;
    let mut height = rows.checked_mul(16 * field)?;
    if r.bit()? {
        let mut crop = [0i32; 4]; // left, right, top, bottom
        for side in &mut crop {
            *side = i32::try_from(r.ue()?).ok()?;
        }
        let (unit_x, unit_y) = match (separate_colour_planes, chroma_format) {
            (false, 1) => (2, 2),
            (false, 2) => (2, 1),
            _ => (1, 1),
        };
        width = width.checked_sub(crop[0].checked_add(crop[1])?.checked_mul(unit_x)?)?;
        height = height.checked_sub(crop[2].checked_add(crop[3])?.checked_mul(unit_y * field)?)?;
    }
    if width <= 0 || height <= 0 || width > 16_384 || height > 16_384 {
        return None;
    }

    // The rest says how to show the picture; a stream may leave it out.
    let mut colour = VuiColour::default();
    let mut sample_aspect_ratio = None;
    // Without a word on it, as many pictures as a decoder has to keep at this size.
    let blocks = (columns * rows * field) as u32;
    let mut reorder = match order_type {
        2 => 0,
        _ => (most_kept_blocks(level) / blocks.max(1)).min(16),
    };
    let mut vui = || -> Option<()> {
        if !r.bit()? {
            return None;
        }
        if r.bit()? {
            sample_aspect_ratio = match r.bits(8)? {
                255 => Some((r.bits(16)? as i32, r.bits(16)? as i32)),
                code => aspect_ratio(code),
            }
            .filter(|&(w, h)| w > 0 && h > 0);
        }
        if r.bit()? {
            r.skip(1)?; // overscan_appropriate_flag
        }
        if r.bit()? {
            r.skip(3)?; // video_format
            colour.full_range = Some(r.bit()?);
            if r.bit()? {
                colour.primaries = Some(r.bits(8)? as u8);
                colour.transfer = Some(r.bits(8)? as u8);
                colour.matrix = Some(r.bits(8)? as u8);
            }
        }
        if r.bit()? {
            r.ue()?; // chroma_sample_loc_type_top_field
            r.ue()?; // chroma_sample_loc_type_bottom_field
        }
        if r.bit()? {
            r.skip(65)?; // num_units_in_tick, time_scale, fixed_frame_rate_flag
        }
        let mut buffering = false;
        for _ in 0..2 {
            if r.bit()? {
                buffering = true;
                skip_hrd(&mut r)?;
            }
        }
        if buffering {
            r.skip(1)?; // low_delay_hrd_flag
        }
        r.skip(1)?; // pic_struct_present_flag
        if r.bit()? {
            r.skip(1)?; // motion_vectors_over_pic_boundaries_flag
            for _ in 0..4 {
                r.ue()?; // the most bytes a picture, bits a block, and vectors' lengths
            }
            reorder = r.ue()?.min(16);
        }
        Some(())
    };
    vui();
    Some(Sps {
        id,
        profile,
        chroma_format,
        bit_depth_luma,
        bit_depth_chroma,
        width,
        height,
        sample_aspect_ratio,
        colour,
        separate_colour_planes,
        frame_num_bits,
        order_type,
        order_bits,
        frames_only,
        reorder,
    })
}

/// Table A-1: how many 16x16 blocks of finished pictures a decoder of this level keeps.
fn most_kept_blocks(level: u32) -> u32 {
    match level {
        0..=10 => 396,
        11 => 900,
        12..=20 => 2_376,
        21 => 4_752,
        22..=30 => 8_100,
        31 => 18_000,
        32 => 20_480,
        33..=41 => 32_768,
        42 => 34_816,
        43..=50 => 110_400,
        51..=52 => 184_320,
        _ => 696_320,
    }
}

/// Passes over how a stream is buffered (E.1.2).
fn skip_hrd(r: &mut Bits) -> Option<()> {
    let count = r.ue()?;
    if count > 31 {
        return None;
    }
    r.skip(8)?;
    for _ in 0..=count {
        r.ue()?;
        r.ue()?;
        r.skip(1)?;
    }
    r.skip(20)
}

/// Table E-1: the pixel shapes that have a code of their own (H.265 shares it).
pub(crate) fn aspect_ratio(code: u32) -> Option<(i32, i32)> {
    const SHAPES: [(i32, i32); 16] = [
        (1, 1),
        (12, 11),
        (10, 11),
        (16, 11),
        (40, 33),
        (24, 11),
        (20, 11),
        (32, 11),
        (80, 33),
        (18, 11),
        (15, 11),
        (64, 33),
        (160, 99),
        (4, 3),
        (3, 2),
        (2, 1),
    ];
    SHAPES.get((code as usize).checked_sub(1)?).copied()
}

fn scaling_list(r: &mut Bits, size: usize) -> Option<()> {
    let (mut last, mut next) = (8i32, 8i32);
    for _ in 0..size {
        if next != 0 {
            next = (last.checked_add(r.se()?)?).rem_euclid(256);
        }
        if next != 0 {
            last = next;
        }
    }
    Some(())
}

/// A picture parameter set's id, and the id of the sequence set it builds on.
pub fn pps_ids(unit: &[u8]) -> Option<(u32, u32)> {
    if nal_type(unit)? != nal::PPS {
        return None;
    }
    let head = unescape(unit.get(1..unit.len().min(16))?);
    let mut r = Bits::new(&head);
    let ids = (r.ue()?, r.ue()?);
    (ids.0 <= 255 && ids.1 <= 31).then_some(ids)
}

/// Whether a picture set's slices say when each half of an interlaced picture shows.
pub fn pps_orders_fields(unit: &[u8]) -> bool {
    let read = || {
        let head = unescape(unit.get(1..unit.len().min(16))?);
        let mut r = Bits::new(&head);
        r.ue()?; // pic_parameter_set_id
        r.ue()?; // seq_parameter_set_id
        r.skip(1)?; // entropy_coding_mode_flag
        r.bit()
    };
    read().unwrap_or(false)
}

/// The units in an `avcC` record, and how many bytes their pictures' lengths take.
pub fn avcc_units(record: &[u8]) -> Option<(usize, Vec<&[u8]>)> {
    let length_size = usize::from(record.get(4)? & 3) + 1;
    let mut units = Vec::new();
    let mut at = 5;
    for mask in [31, 255] {
        let count = record.get(at)? & mask;
        at += 1;
        for _ in 0..count {
            let length = usize::from(u16::from_be_bytes([*record.get(at)?, *record.get(at + 1)?]));
            units.push(record.get(at + 2..at + 2 + length)?);
            at += 2 + length;
        }
    }
    Some((length_size, units))
}

/// Whether a picture is made of two halves (fields), each with its own moment.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum Fields {
    /// No: all its lines show the same moment.
    #[default]
    Whole,
    /// It may be; the lines from the top one on come first.
    TopFirst,
    BottomFirst,
}

/// Which lines of the picture a coded picture holds.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Lines {
    /// All of them (a frame).
    All,
    /// Every other one, starting at the top (a field).
    Top,
    Bottom,
}

/// What Tunnel reads from a slice header.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Slice {
    pub idr: bool,
    /// Every slice of its kind is coded on its own, without other pictures.
    pub intra: bool,
    /// Other pictures may be built from this one.
    pub reference: bool,
    pub frame_num: u32,
    pub lines: Lines,
    pub fields: Fields,
    /// The low bits of the picture's place in display order (`order_type` 0).
    pub order: Option<u32>,
    /// How many low bits those are.
    pub order_bits: u32,
}

/// The id of the picture parameter set a slice uses.
pub fn slice_pps(unit: &[u8]) -> Option<u32> {
    let head = unescape(unit.get(1..unit.len().min(24))?);
    let mut r = Bits::new(&head);
    r.ue()?; // first_mb_in_slice
    r.ue()?; // slice_type
    r.ue()
}

/// Reads a slice header (NAL types 1 and 5) as far as the picture's order. `orders_fields`:
/// what [`pps_orders_fields`] says of its picture set.
pub fn parse_slice(unit: &[u8], sps: &Sps, orders_fields: bool) -> Option<Slice> {
    let idr = match nal_type(unit)? {
        nal::SLICE => false,
        nal::IDR => true,
        _ => return None,
    };
    let head = unescape(unit.get(1..unit.len().min(48))?);
    let mut r = Bits::new(&head);
    r.ue()?; // first_mb_in_slice
    let intra = matches!(r.ue()?, 2 | 4 | 7 | 9);
    r.ue()?; // pic_parameter_set_id
    if sps.separate_colour_planes {
        r.skip(2)?;
    }
    let frame_num = r.bits(sps.frame_num_bits)?;
    let mut lines = Lines::All;
    if !sps.frames_only && r.bit()? {
        lines = if r.bit()? { Lines::Bottom } else { Lines::Top };
    }
    if idr {
        r.ue()?; // idr_pic_id
    }
    let order = match sps.order_type {
        0 => Some(r.bits(sps.order_bits)?),
        _ => None,
    };
    let bottom_first = match lines {
        // How much later the bottom half shows than the top one.
        Lines::All if !sps.frames_only && order.is_some() && orders_fields => r.se()? < 0,
        lines => lines == Lines::Bottom,
    };
    Some(Slice {
        idr,
        intra,
        reference: unit[0] >> 5 != 0,
        frame_num,
        lines,
        fields: match (sps.frames_only, bottom_first) {
            (true, _) => Fields::Whole,
            (false, false) => Fields::TopFirst,
            (false, true) => Fields::BottomFirst,
        },
        order,
        order_bits: sps.order_bits,
    })
}

/// An `avcC` record (AVCDecoderConfigurationRecord, ISO/IEC 14496-15) with
/// four-byte lengths, from a stream's parameter sets.
pub fn avcc(sets: &[&[u8]], pictures: &[&[u8]]) -> Option<Vec<u8>> {
    let first = sets.first().filter(|s| s.len() >= 4)?;
    let sps = parse_sps(first)?;
    if sets.len() > 31 || pictures.is_empty() || pictures.len() > 255 {
        return None;
    }
    let mut out = vec![1, first[1], first[2], first[3], 0xFF];
    let push = |out: &mut Vec<u8>, unit: &[u8]| -> Option<()> {
        out.extend_from_slice(&u16::try_from(unit.len()).ok()?.to_be_bytes());
        out.extend_from_slice(unit);
        Some(())
    };
    out.push(0xE0 | sets.len() as u8);
    for unit in sets {
        push(&mut out, unit)?;
    }
    out.push(pictures.len() as u8);
    for unit in pictures {
        push(&mut out, unit)?;
    }
    if !matches!(sps.profile, 66 | 77 | 88) {
        out.push(0xFC | sps.chroma_format as u8);
        out.push(0xF8 | (sps.bit_depth_luma.wrapping_sub(8) & 7));
        out.push(0xF8 | (sps.bit_depth_chroma.wrapping_sub(8) & 7));
        out.push(0); // no SPS extensions
    }
    Some(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn hex(s: &str) -> Vec<u8> {
        (0..s.len())
            .step_by(2)
            .map(|i| u8::from_str_radix(&s[i..i + 2], 16).unwrap())
            .collect()
    }

    // x264's parameter sets for a 1920x1080 film (1088 coded rows, 8 cropped).
    const SPS_1080: &str = "67640028acd940780227e5c05a810100a0000003002000000601e30632c0";
    const PPS_1080: &str = "68ebe3cb22c0";

    #[test]
    fn reads_a_1080p_sps() {
        let sps = parse_sps(&hex(SPS_1080)).expect("SPS");
        assert_eq!((sps.width, sps.height), (1920, 1080));
        assert_eq!((sps.profile, sps.bit_depth_luma), (100, 8));
        assert!(sps.frames_only);
        assert_eq!(sps.reorder, 2);
        assert_eq!(sps.colour.matrix, Some(1), "BT.709");
        assert_eq!(sps.sample_aspect_ratio, Some((1, 1)));
        assert_eq!(pps_ids(&hex(PPS_1080)), Some((0, 0)));
    }

    #[test]
    fn builds_an_avcc_record() {
        let (sps, pps) = (hex(SPS_1080), hex(PPS_1080));
        let record = avcc(&[&sps], &[&pps]).expect("avcC");
        assert_eq!(record[..6], [1, 0x64, 0, 0x28, 0xFF, 0xE1]);
        assert_eq!(record[6..8], (sps.len() as u16).to_be_bytes());
        assert_eq!(record[8..8 + sps.len()], sps);
        let rest = &record[8 + sps.len()..];
        assert_eq!(rest[..3], [1, 0, pps.len() as u8]);
        assert_eq!(rest[3 + pps.len()..], [0xFD, 0xF8, 0xF8, 0]);
        assert_eq!(avcc_units(&record), Some((4, vec![&sps[..], &pps[..]])));
        assert!(avcc_units(&record[..20]).is_none(), "cut short");
        assert!(avcc(&[&sps], &[]).is_none(), "no picture set");
    }

    #[test]
    fn refuses_other_units_and_short_data() {
        assert!(parse_sps(&hex(PPS_1080)).is_none());
        assert!(parse_sps(&hex(&SPS_1080[..16])).is_none());
        assert!(parse_sps(&[]).is_none());
        assert!(pps_ids(&[0x68]).is_none());
    }
}
