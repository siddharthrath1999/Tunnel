//! Dolby Vision profile 7 (UHD Blu-ray: a base layer plus an enhancement
//! layer) isn't supported by Apple's decoder: described as profile 7, a file
//! plays its base layer at best, and some (FFmpeg's samples) don't decode at
//! all, even with the enhancement layer removed. The engine converts it to
//! profile 8.1 as packets are read: the enhancement layer is dropped and each
//! RPU (the per-frame Dolby Vision metadata) is rewritten for 8.1, which Apple
//! decodes natively. The picture is the HDR10-compatible base layer with
//! Dolby Vision mapping on top; a full enhancement layer's extra detail is
//! lost, as on most players. RPU work is done by the `dolby_vision` crate (MIT).

use dolby_vision::rpu::ConversionMode;
use dolby_vision::rpu::dovi_rpu::DoviRpu;
use dolby_vision::rpu::rpu_data_nlq::DoviELType;

use crate::DolbyVision;
use crate::hevc::{self, nal};

/// What a profile 7 enhancement layer carries.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum EnhancementLayer {
    /// A minimal enhancement layer (MEL): next to nothing beyond the base layer.
    Minimal,
    /// A full enhancement layer (FEL): real extra picture detail.
    Full,
}

impl From<&DoviELType> for EnhancementLayer {
    fn from(el: &DoviELType) -> Self {
        match el {
            DoviELType::MEL => EnhancementLayer::Minimal,
            DoviELType::FEL => EnhancementLayer::Full,
        }
    }
}

/// What an RPU says about the stream it belongs to.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct RpuInfo {
    pub profile: u8,
    pub enhancement_layer: Option<EnhancementLayer>,
}

/// Reads an RPU NAL unit (type 62, starting with its two-byte header).
pub fn rpu_info(unit: &[u8]) -> Option<RpuInfo> {
    let rpu = DoviRpu::parse_unspec62_nalu(unit).ok()?;
    Some(RpuInfo {
        profile: rpu.dovi_profile,
        enhancement_layer: rpu.el_type.as_ref().map(EnhancementLayer::from),
    })
}

/// The configuration record that describes a stream after conversion to 8.1.
pub fn converted_record(source: &DolbyVision) -> DolbyVision {
    DolbyVision {
        profile: 8,
        bl_signal_compatibility_id: 1,
        rpu_present: true,
        el_present: false,
        bl_present: true,
        md_compression: 0,
        ..*source
    }
}

/// Converts the packets of one profile 7 stream to profile 8.1.
#[derive(Debug)]
pub struct Profile7To81 {
    length_size: usize,
    /// Learnt from the first RPU that parses.
    enhancement_layer: Option<EnhancementLayer>,
    /// RPUs that couldn't be converted; their frames go out without one.
    failed_rpus: u64,
}

impl Profile7To81 {
    /// `length_size` is the NAL length prefix size from the stream's `hvcC`.
    pub fn new(length_size: usize) -> Self {
        Self {
            length_size,
            enhancement_layer: None,
            failed_rpus: 0,
        }
    }

    pub fn enhancement_layer(&self) -> Option<EnhancementLayer> {
        self.enhancement_layer
    }

    pub fn failed_rpus(&self) -> u64 {
        self.failed_rpus
    }

    /// Writes `packet` into `out` without its enhancement layer and with its
    /// RPU rewritten for 8.1. Returns `false`, leaving `out` unspecified, when
    /// the packet can't be split into NAL units; pass it through unchanged then.
    pub fn convert(&mut self, packet: &[u8], out: &mut Vec<u8>) -> bool {
        out.clear();
        let Some(units) = hevc::split_length_prefixed(packet, self.length_size) else {
            return false;
        };
        out.reserve(packet.len());
        for unit in units {
            let written = match hevc::nal_type(unit) {
                Some(nal::UNSPEC63) => continue,
                Some(nal::UNSPEC62) => match self.convert_rpu(unit) {
                    Some(rpu) => self.push(out, &rpu),
                    None => {
                        self.failed_rpus += 1;
                        continue;
                    }
                },
                _ => self.push(out, unit),
            };
            if !written {
                return false;
            }
        }
        true
    }

    fn convert_rpu(&mut self, unit: &[u8]) -> Option<Vec<u8>> {
        let mut rpu = DoviRpu::parse_unspec62_nalu(unit).ok()?;
        if self.enhancement_layer.is_none() {
            self.enhancement_layer = rpu.el_type.as_ref().map(EnhancementLayer::from);
        }
        if rpu.dovi_profile == 7 {
            rpu.convert_with_mode(ConversionMode::To81).ok()?;
        }
        rpu.write_hevc_unspec62_nalu().ok()
    }

    /// Appends one length-prefixed NAL unit; `false` if it's too long for the prefix.
    fn push(&self, out: &mut Vec<u8>, unit: &[u8]) -> bool {
        let len = unit.len();
        if self.length_size < 4 && len >> (8 * self.length_size) != 0 {
            return false;
        }
        for i in (0..self.length_size).rev() {
            out.push((len >> (8 * i)) as u8);
        }
        out.extend_from_slice(unit);
        true
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn packet(units: &[&[u8]]) -> Vec<u8> {
        let mut out = Vec::new();
        for u in units {
            out.extend_from_slice(&(u.len() as u32).to_be_bytes());
            out.extend_from_slice(u);
        }
        out
    }

    #[test]
    fn drops_the_enhancement_layer_and_keeps_the_base_layer() {
        let slice: &[u8] = &[0x28, 0x01, 0xaf, 0x10]; // IDR_N_LP base-layer slice
        let el: &[u8] = &[0x7e, 0x01, 0x28, 0x01, 0x55]; // wrapped enhancement-layer slice
        let mut converter = Profile7To81::new(4);
        let mut out = Vec::new();
        assert!(converter.convert(&packet(&[slice, el]), &mut out));
        assert_eq!(out, packet(&[slice]));
    }

    #[test]
    fn a_broken_rpu_is_dropped_and_counted() {
        let slice: &[u8] = &[0x28, 0x01, 0xaf, 0x10];
        let rpu: &[u8] = &[0x7c, 0x01, 0x19, 0x08, 0x09, 0x00]; // too short to parse
        let mut converter = Profile7To81::new(4);
        let mut out = Vec::new();
        assert!(converter.convert(&packet(&[slice, rpu]), &mut out));
        assert_eq!(out, packet(&[slice]));
        assert_eq!(converter.failed_rpus(), 1);
    }

    #[test]
    fn a_packet_that_does_not_split_is_refused() {
        let mut converter = Profile7To81::new(4);
        let mut out = Vec::new();
        assert!(!converter.convert(&[0, 0, 0, 9, 0x28], &mut out));
    }

    #[test]
    fn record_after_conversion_is_8_1() {
        let source = DolbyVision {
            version_major: 1,
            version_minor: 0,
            profile: 7,
            level: 6,
            rpu_present: true,
            el_present: true,
            bl_present: true,
            bl_signal_compatibility_id: 6,
            md_compression: 0,
        };
        let converted = converted_record(&source);
        assert_eq!((converted.profile, converted.level), (8, 6));
        assert_eq!(converted.bl_signal_compatibility_id, 1);
        assert!(converted.rpu_present && converted.bl_present && !converted.el_present);
        assert_eq!(converted.box_type(), *b"dvvC");
    }
}
