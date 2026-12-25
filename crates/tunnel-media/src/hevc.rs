//! Small HEVC helpers: NAL units, `hvcC` records and the colour fields of a
//! sequence parameter set (SPS). Only what the engine needs to describe
//! streams correctly to Apple; decoding is Apple's job.

use crate::bits::Bits;

/// HEVC NAL unit types the engine looks at.
pub mod nal {
    pub const VPS: u8 = 32;
    pub const SPS: u8 = 33;
    pub const PPS: u8 = 34;
    pub const DELIMITER: u8 = 35;
    pub const END_OF_SEQUENCE: u8 = 36;
    pub const END_OF_STREAM: u8 = 37;
    pub const FILLER: u8 = 38;
    /// A Dolby Vision RPU.
    pub const UNSPEC62: u8 = 62;
    /// A Dolby Vision enhancement-layer NAL unit, wrapped in a second header.
    pub const UNSPEC63: u8 = 63;
}

/// The type of a NAL unit, from the first byte of its header.
pub fn nal_type(unit: &[u8]) -> Option<u8> {
    unit.first().map(|b| (b >> 1) & 0x3F)
}

/// Splits length-prefixed NAL units, as stored in MP4 and Matroska packets.
/// `None` when a length runs past the end of the data.
pub fn split_length_prefixed(data: &[u8], length_size: usize) -> Option<Vec<&[u8]>> {
    if !(1..=4).contains(&length_size) {
        return None;
    }
    let mut units = Vec::new();
    let mut rest = data;
    while !rest.is_empty() {
        let (prefix, tail) = rest.split_at_checked(length_size)?;
        let len = prefix
            .iter()
            .fold(0usize, |acc, &b| (acc << 8) | b as usize);
        let (unit, tail) = tail.split_at_checked(len)?;
        units.push(unit);
        rest = tail;
    }
    Some(units)
}

/// Splits an Annex B byte stream (NAL units after `00 00 01` start codes).
pub fn split_annex_b(data: &[u8]) -> Vec<&[u8]> {
    let mut starts = Vec::new();
    let mut i = 0;
    while i + 3 <= data.len() {
        if data[i] == 0 && data[i + 1] == 0 && data[i + 2] == 1 {
            starts.push(i + 3);
            i += 3;
        } else {
            i += 1;
        }
    }
    let mut units = Vec::with_capacity(starts.len());
    for (k, &start) in starts.iter().enumerate() {
        let mut end = starts.get(k + 1).map_or(data.len(), |&next| next - 3);
        // Drop the extra zero of a four-byte start code and any trailing zeros.
        while end > start && data[end - 1] == 0 {
            end -= 1;
        }
        if end > start {
            units.push(&data[start..end]);
        }
    }
    units
}

/// A parsed `hvcC` record (HEVCDecoderConfigurationRecord, ISO/IEC 14496-15).
#[derive(Debug, Clone)]
pub struct Hvcc<'a> {
    /// The fixed 22 bytes before the arrays.
    header: &'a [u8],
    /// The NAL units of every array, in order.
    units: Vec<&'a [u8]>,
}

impl<'a> Hvcc<'a> {
    /// Parses an `hvcC` record. `None` if `data` isn't one (for example Annex B
    /// parameter sets) or is cut short.
    pub fn parse(data: &'a [u8]) -> Option<Self> {
        if data.len() < 23 || data[0] != 1 {
            return None;
        }
        let (header, rest) = data.split_at(22);
        let (&arrays, mut rest) = rest.split_first()?;
        let mut units = Vec::new();
        for _ in 0..arrays {
            // array_completeness, reserved bit and NAL unit type, then the count.
            let (n, tail) = rest.get(1..)?.split_at_checked(2)?;
            rest = tail;
            for _ in 0..u16::from_be_bytes([n[0], n[1]]) {
                let (len, tail) = rest.split_at_checked(2)?;
                let (unit, tail) =
                    tail.split_at_checked(u16::from_be_bytes([len[0], len[1]]) as usize)?;
                units.push(unit);
                rest = tail;
            }
        }
        Some(Self { header, units })
    }

    /// Bytes in each NAL unit's length prefix inside packets.
    pub fn length_size(&self) -> usize {
        (self.header[21] & 0x03) as usize + 1
    }

    /// Every NAL unit in the record, in order.
    pub fn units(&self) -> impl Iterator<Item = &'a [u8]> + '_ {
        self.units.iter().copied()
    }
}

/// The first SPS in a stream's codec configuration: an `hvcC` record or
/// Annex B parameter sets.
pub fn find_sps(extradata: &[u8]) -> Option<&[u8]> {
    match Hvcc::parse(extradata) {
        Some(hvcc) => hvcc.units().find(|u| nal_type(u) == Some(nal::SPS)),
        None => split_annex_b(extradata)
            .into_iter()
            .find(|u| nal_type(u) == Some(nal::SPS)),
    }
}

/// Colour signalling from an SPS's video usability information, as ITU-T
/// H.273 code points. Fields are `None` when the stream doesn't say.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub struct VuiColour {
    pub primaries: Option<u8>,
    pub transfer: Option<u8>,
    pub matrix: Option<u8>,
    pub full_range: Option<bool>,
}

/// What Tunnel reads from an SPS: the picture's size (once cropped), its pixel
/// shape, chroma format and bit depths, and the colour signalling.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct SpsInfo {
    pub width: i32,
    pub height: i32,
    pub sample_aspect_ratio: Option<(i32, i32)>,
    pub chroma_format: u32,
    pub bit_depth: u8,
    pub bit_depth_chroma: u8,
    pub colour: VuiColour,
    /// How many pictures can be stored before one that's shown ahead of them.
    pub reorder: u32,
}

/// Reads an SPS NAL unit (with its two-byte header). `None` if the unit
/// isn't an SPS or can't be parsed as far as the colour fields.
pub fn sps_info(sps: &[u8]) -> Option<SpsInfo> {
    if nal_type(sps)? != nal::SPS {
        return None;
    }
    let rbsp = unescape(sps.get(2..)?);
    let mut r = Bits::new(&rbsp);

    r.skip(4)?; // sps_video_parameter_set_id
    let max_sub_layers_minus1 = r.bits(3)? as usize;
    r.skip(1)?; // sps_temporal_id_nesting_flag
    profile_tier_level(&mut r, max_sub_layers_minus1)?;
    r.ue()?; // sps_seq_parameter_set_id
    let chroma_format = r.ue()?;
    if chroma_format == 3 {
        r.skip(1)?; // separate_colour_plane_flag
    }
    let mut width = i32::try_from(r.ue()?).ok()?;
    let mut height = i32::try_from(r.ue()?).ok()?;
    if r.bit()? {
        let mut crop = [0i32; 4]; // the conformance window: left, right, top, bottom
        for side in &mut crop {
            *side = i32::try_from(r.ue()?).ok()?;
        }
        let unit_x = if matches!(chroma_format, 1 | 2) { 2 } else { 1 };
        let unit_y = if chroma_format == 1 { 2 } else { 1 };
        width = width.checked_sub(crop[0].checked_add(crop[1])?.checked_mul(unit_x)?)?;
        height = height.checked_sub(crop[2].checked_add(crop[3])?.checked_mul(unit_y)?)?;
    }
    let bit_depth = u8::try_from(r.ue()?.checked_add(8)?).ok()?;
    let bit_depth_chroma = u8::try_from(r.ue()?.checked_add(8)?).ok()?;
    let poc_lsb_bits = r.ue()?.checked_add(4)?;
    let first = if r.bit()? { 0 } else { max_sub_layers_minus1 };
    let mut reorder = 0;
    for _ in first..=max_sub_layers_minus1 {
        r.ue()?; // sps_max_dec_pic_buffering_minus1
        reorder = r.ue()?.min(16); // sps_max_num_reorder_pics
        r.ue()?; // sps_max_latency_increase_plus1
    }
    for _ in 0..6 {
        r.ue()?; // coding and transform block sizes, transform hierarchy depths
    }
    if r.bit()? && r.bit()? {
        scaling_list_data(&mut r)?;
    }
    r.skip(2)?; // amp_enabled_flag, sample_adaptive_offset_enabled_flag
    if r.bit()? {
        r.skip(8)?; // pcm sample bit depths
        r.ue()?;
        r.ue()?;
        r.skip(1)?;
    }
    let sets = r.ue()? as usize;
    if sets > 64 {
        return None;
    }
    let mut delta_pocs = Vec::with_capacity(sets);
    for index in 0..sets {
        let count = short_term_ref_pic_set(&mut r, index, &delta_pocs)?;
        delta_pocs.push(count);
    }
    if r.bit()? {
        let long_term = r.ue()?;
        if long_term > 32 {
            return None;
        }
        for _ in 0..long_term {
            r.skip(poc_lsb_bits as usize + 1)?; // lt_ref_pic_poc_lsb_sps, used flag
        }
    }
    r.skip(2)?; // sps_temporal_mvp_enabled_flag, strong_intra_smoothing_enabled_flag

    let mut info = SpsInfo {
        width,
        height,
        sample_aspect_ratio: None,
        chroma_format,
        bit_depth,
        bit_depth_chroma,
        colour: VuiColour::default(),
        reorder,
    };
    let colour = &mut info.colour;
    if !r.bit()? {
        return Some(info); // no VUI
    }
    if r.bit()? {
        info.sample_aspect_ratio = match r.bits(8)? {
            255 => Some((r.bits(16)? as i32, r.bits(16)? as i32)),
            code => crate::h264::aspect_ratio(code),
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
    Some(info)
}

/// A parameter set's own id: VPS, SPS or PPS. `None` for any other unit.
pub fn set_id(unit: &[u8]) -> Option<u32> {
    let rbsp = unescape(unit.get(2..unit.len().min(160))?);
    let mut r = Bits::new(&rbsp);
    match nal_type(unit)? {
        nal::VPS => r.bits(4),
        nal::SPS => {
            r.skip(4)?;
            let max_sub_layers_minus1 = r.bits(3)? as usize;
            r.skip(1)?;
            profile_tier_level(&mut r, max_sub_layers_minus1)?;
            r.ue().filter(|&id| id <= 15)
        }
        nal::PPS => r.ue().filter(|&id| id <= 63),
        _ => None,
    }
}

/// An `hvcC` record (HEVCDecoderConfigurationRecord, ISO/IEC 14496-15) with
/// four-byte lengths, from a stream's parameter sets.
pub fn hvcc(vps: &[&[u8]], sps: &[&[u8]], pps: &[&[u8]]) -> Option<Vec<u8>> {
    let first = sps.first()?;
    let info = sps_info(first)?;
    if vps.is_empty() || pps.is_empty() {
        return None;
    }
    // The profile, tier and level: 12 bytes, just as the SPS spells them.
    let head = unescape(first.get(2..first.len().min(40))?);
    let layers = *head.first()?;
    let mut out = vec![1];
    out.extend_from_slice(head.get(1..13)?);
    out.extend_from_slice(&[0xF0, 0, 0xFC]);
    out.push(0xFC | (info.chroma_format as u8 & 3));
    out.push(0xF8 | (info.bit_depth.wrapping_sub(8) & 7));
    out.push(0xF8 | (info.bit_depth_chroma.wrapping_sub(8) & 7));
    out.extend_from_slice(&[0, 0]);
    // Temporal layers, whether they nest, and four-byte lengths.
    out.push(((((layers >> 1) & 7) + 1) << 3) | ((layers & 1) << 2) | 3);
    out.push(3);
    for (kind, units) in [(nal::VPS, vps), (nal::SPS, sps), (nal::PPS, pps)] {
        out.push(0x80 | kind);
        out.extend_from_slice(&u16::try_from(units.len()).ok()?.to_be_bytes());
        for unit in units {
            out.extend_from_slice(&u16::try_from(unit.len()).ok()?.to_be_bytes());
            out.extend_from_slice(unit);
        }
    }
    Some(out)
}

fn profile_tier_level(r: &mut Bits, max_sub_layers_minus1: usize) -> Option<()> {
    // general_profile_space … general_inbld_flag (88 bits), general_level_idc (8).
    r.skip(96)?;
    let mut present = [(false, false); 7];
    for flags in present.iter_mut().take(max_sub_layers_minus1) {
        *flags = (r.bit()?, r.bit()?);
    }
    if max_sub_layers_minus1 > 0 {
        r.skip(2 * (8 - max_sub_layers_minus1))?; // reserved_zero_2bits
    }
    for &(profile, level) in present.iter().take(max_sub_layers_minus1) {
        if profile {
            r.skip(88)?;
        }
        if level {
            r.skip(8)?;
        }
    }
    Some(())
}

fn scaling_list_data(r: &mut Bits) -> Option<()> {
    for size_id in 0..4u32 {
        let matrices = if size_id == 3 { 2 } else { 6 };
        for _ in 0..matrices {
            if !r.bit()? {
                r.ue()?; // scaling_list_pred_matrix_id_delta
            } else {
                let coefficients = 64.min(1u32 << (4 + (size_id << 1)));
                if size_id > 1 {
                    r.se()?; // scaling_list_dc_coef_minus8
                }
                for _ in 0..coefficients {
                    r.se()?; // scaling_list_delta_coef
                }
            }
        }
    }
    Some(())
}

/// Parses `st_ref_pic_set(index)` inside an SPS and returns its number of
/// delta POCs, which a later set predicted from it needs. Counts entries the
/// way FFmpeg's decoder does.
fn short_term_ref_pic_set(r: &mut Bits, index: usize, delta_pocs: &[u32]) -> Option<u32> {
    if index != 0 && r.bit()? {
        // Predicted from the previous set (delta_idx_minus1 is absent in an SPS).
        r.skip(1)?; // delta_rps_sign
        r.ue()?; // abs_delta_rps_minus1
        let reference = *delta_pocs.get(index - 1)?;
        let mut count = 0;
        for _ in 0..=reference {
            let used = r.bit()?;
            if used || r.bit()? {
                count += 1;
            }
        }
        Some(count)
    } else {
        let negative = r.ue()?;
        let positive = r.ue()?;
        if negative > 16 || positive > 16 {
            return None;
        }
        for _ in 0..negative + positive {
            r.ue()?; // delta_poc_minus1
            r.skip(1)?; // used_by_curr_pic_flag
        }
        Some(negative + positive)
    }
}

/// Removes emulation-prevention bytes (the `03` in `00 00 03`).
pub(crate) fn unescape(data: &[u8]) -> Vec<u8> {
    let mut out = Vec::with_capacity(data.len());
    let mut zeros = 0;
    for &b in data {
        if zeros >= 2 && b == 3 {
            zeros = 0;
            continue;
        }
        zeros = if b == 0 { zeros + 1 } else { 0 };
        out.push(b);
    }
    out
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

    // SPS units from Tunnel's own generated clips (scripts/make-test-clips.sh
    // and make-dv-clips.sh): Apple's encoder at 4K, and x265 at 1080p, whose
    // SPS predicts reference picture sets from each other.
    const SPS_APPLE_PQ: &str =
        "420101022000000300b00000030000030096a001e020021c4d8817b916452ffcb9fc4feb016a12201201";
    const SPS_X265_PQ: &str = "420101222000000300900000030000030078a003c0801107cad965654a4c2f016a122013c2000007d20000bb80c2492cbc0002625a0001312d10";
    const SPS_X265_HLG: &str = "420101222000000300900000030000030078a003c0801107cad965654a4c2f016a122413c2000007d20000bb80c2492cbc0002625a0001312d10";

    fn colour(sps: &str) -> Option<VuiColour> {
        sps_info(&hex(sps)).map(|i| i.colour)
    }

    #[test]
    fn reads_colour_from_real_sps_units() {
        let pq = VuiColour {
            primaries: Some(9),
            transfer: Some(16),
            matrix: Some(9),
            full_range: Some(false),
        };
        assert_eq!(colour(SPS_APPLE_PQ), Some(pq));
        assert_eq!(colour(SPS_X265_PQ), Some(pq));
        let hlg = VuiColour {
            transfer: Some(18),
            ..pq
        };
        assert_eq!(colour(SPS_X265_HLG), Some(hlg));
        for sps in [SPS_APPLE_PQ, SPS_X265_PQ, SPS_X265_HLG] {
            assert_eq!(
                sps_info(&hex(sps)).map(|i| i.bit_depth),
                Some(10),
                "Main 10"
            );
        }
    }

    #[test]
    fn rejects_other_units_and_short_data() {
        assert_eq!(sps_info(&[0x40, 0x01, 0x0c]), None); // a VPS
        assert_eq!(sps_info(&hex(&SPS_X265_PQ[..40])), None);
    }

    #[test]
    fn exp_golomb_codes() {
        // 1 | 010 | 011 | 00100 | 00101 -> ue 0, 1, 2, 3, 4
        let data = [0b1010_0110, 0b0100_0010, 0b1000_0000];
        let mut r = Bits::new(&data);
        assert_eq!(
            (0..5).map(|_| r.ue().unwrap()).collect::<Vec<_>>(),
            [0, 1, 2, 3, 4]
        );
        // se: 010 -> 1, 011 -> -1, 00100 -> 2
        let data = [0b0100_1100, 0b1000_0000];
        let mut r = Bits::new(&data);
        assert_eq!((r.se(), r.se(), r.se()), (Some(1), Some(-1), Some(2)));
    }

    #[test]
    fn unescape_removes_emulation_prevention() {
        assert_eq!(
            unescape(&[0, 0, 3, 1, 0, 0, 3, 0, 0, 3]),
            [0, 0, 1, 0, 0, 0, 0]
        );
    }

    fn hvcc_with(arrays: &[(u8, &[&[u8]])]) -> Vec<u8> {
        let mut out = vec![
            1, 0x01, 0x60, 0, 0, 0, 0x90, 0, 0, 0, 0, 0, 0x5d, 0xf0, 0, 0xfc, 0xfd, 0xfa, 0xfa, 0,
            0, 0x0f,
        ];
        out.push(arrays.len() as u8);
        for (t, units) in arrays {
            out.push(0x80 | t);
            out.extend_from_slice(&(units.len() as u16).to_be_bytes());
            for u in *units {
                out.extend_from_slice(&(u.len() as u16).to_be_bytes());
                out.extend_from_slice(u);
            }
        }
        out
    }

    #[test]
    fn parses_hvcc_and_finds_its_sps() {
        let sps = hex(SPS_X265_PQ);
        let (vps, pps, sei): (&[u8], &[u8], &[u8]) =
            (&[0x40, 1, 0xaa], &[0x44, 1, 0xbb], &[0x4e, 1, 0xcc]);
        let record = hvcc_with(&[(32, &[vps]), (33, &[&sps]), (34, &[pps]), (39, &[sei, sei])]);
        let hvcc = Hvcc::parse(&record).expect("hvcC");
        assert_eq!(hvcc.length_size(), 4);
        assert_eq!(hvcc.units().count(), 5);
        assert_eq!(find_sps(&record), Some(&sps[..]));
        assert!(
            Hvcc::parse(&record[..record.len() - 1]).is_none(),
            "cut short"
        );
    }

    #[test]
    fn builds_an_hvcc_record_that_parses_back() {
        let sps = hex(SPS_X265_PQ);
        let (vps, pps): (&[u8], &[u8]) = (&[0x40, 1, 0x0c, 0x01], &[0x44, 1, 0xc1, 0x72]);
        let record = hvcc(&[vps], &[&sps], &[pps]).expect("hvcC");
        let parsed = Hvcc::parse(&record).expect("parses");
        assert_eq!(parsed.length_size(), 4);
        assert_eq!(
            parsed.units().collect::<Vec<_>>(),
            [vps, &sps[..], pps],
            "every parameter set, in order"
        );
        assert_eq!(record[1] & 0x1F, 2, "Main 10");
        assert_eq!(record[12], 0x78, "level 4");
        assert_eq!(record[16..19], [0xFD, 0xFA, 0xFA], "4:2:0, 10 bits");
        let info = sps_info(&sps).expect("SPS");
        assert_eq!((info.width, info.height), (1920, 1080));
        assert_eq!(
            (set_id(vps), set_id(&sps), set_id(pps)),
            (Some(0), Some(0), Some(0))
        );
        assert!(hvcc(&[], &[&sps], &[pps]).is_none(), "no VPS");
    }

    #[test]
    fn finds_sps_in_annex_b() {
        let sps = hex(SPS_APPLE_PQ);
        let mut stream = vec![0, 0, 0, 1, 0x40, 1, 0xaa, 0, 0, 1];
        stream.extend_from_slice(&sps);
        stream.extend_from_slice(&[0, 0, 0, 1, 0x44, 1, 0xbb]);
        assert_eq!(find_sps(&stream), Some(&sps[..]));
    }

    #[test]
    fn splits_length_prefixed_units() {
        let data = [0, 0, 0, 2, 0x40, 1, 0, 0, 0, 1, 0x7c];
        assert_eq!(
            split_length_prefixed(&data, 4),
            Some(vec![&[0x40, 1][..], &[0x7c][..]])
        );
        assert_eq!(split_length_prefixed(&data[..9], 4), None);
    }
}
