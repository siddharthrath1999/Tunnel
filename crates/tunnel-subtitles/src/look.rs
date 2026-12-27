//! How plain subtitles (SRT, WebVTT and an MP4's) look: the viewer's font, size, colour, edge,
//! box and height, put into libass's own style. Lengths are for a picture 1080 lines tall, as in
//! `SRT_HEADER`; libass fits them to the picture on screen.

use std::ffi::{CString, c_char, c_int, c_void};

use tunnel_libass_sys as sys;

/// What sets the letters off from the picture.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum Edge {
    /// Tunnel's own: a fine outline and a soft shadow.
    #[default]
    Outline,
    Thick,
    Shadow,
    None,
}

#[derive(Debug, Clone, PartialEq)]
pub struct Look {
    /// A font family on this Mac. One that isn't there is drawn in Helvetica.
    pub font: String,
    pub bold: bool,
    /// 1.0 is Tunnel's own size.
    pub scale: f64,
    /// Red, green and blue.
    pub colour: [u8; 3],
    pub edge: Edge,
    /// How solid the box behind the lines is: 0 is no box, 1 hides the picture behind it.
    pub panel: f64,
    /// How far up the picture the lowest line stands, as a part of the picture's height.
    pub height: f64,
}

impl Default for Look {
    /// What `SRT_HEADER` says.
    fn default() -> Self {
        Self {
            font: "Helvetica Neue".into(),
            bold: false,
            scale: 1.0,
            colour: [255, 255, 255],
            edge: Edge::Outline,
            panel: 0.0,
            height: 64.0 / 1080.0,
        }
    }
}

/// The box's room around the lines: libass adds this much on every side, and `composite` a little
/// more to the left and right, where a line has no empty space of its own.
const PADDING: f64 = 7.0;
const WIDER: f64 = 15.0;
const CORNER: f64 = 13.0;

unsafe extern "C" {
    fn strdup(text: *const c_char) -> *mut c_char;
    fn free(pointer: *mut c_void);
}

impl Look {
    /// Black letters need a light edge and box, everything else dark ones.
    fn behind(&self) -> [u8; 3] {
        let [r, g, b] = self.colour.map(f64::from);
        if 0.2126 * r + 0.7152 * g + 0.0722 * b < 60.0 {
            [255; 3]
        } else {
            [0; 3]
        }
    }

    /// The box's colour as libass hands it back, if there's a box.
    fn box_colour(&self) -> Option<u32> {
        (self.panel > 0.0).then(|| rgba(self.behind(), self.panel))
    }

    /// Writes the look into one of a track's styles.
    ///
    /// # Safety
    /// `style` must belong to a live libass track.
    pub(crate) unsafe fn apply(&self, style: &mut sys::ASS_Style) {
        if let Ok(font) = CString::new(self.font.as_str()) {
            // SAFETY: libass allocates a style's names with malloc and frees them itself.
            unsafe {
                let font = strdup(font.as_ptr());
                if !font.is_null() {
                    free(style.FontName.cast());
                    style.FontName = font;
                }
            }
        }
        style.Bold = c_int::from(self.bold);
        style.PrimaryColour = rgba(self.colour, 1.0);
        style.OutlineColour = rgba(self.behind(), 1.0);
        let (outline, shadow, shade) = match self.edge {
            Edge::Outline => (3.0, 1.5, 127.0 / 255.0),
            Edge::Thick => (5.5, 0.0, 0.0),
            Edge::Shadow => (0.6, 4.5, 0.85),
            Edge::None => (0.0, 0.0, 0.0),
        };
        style.Outline = outline;
        if let Some(colour) = self.box_colour() {
            // libass's fourth border: the usual outline, one box behind the whole line or lines
            // in the shadow's colour, and the shadow's length as the room around them.
            (style.BorderStyle, style.BackColour, style.Shadow) = (4, colour, PADDING);
        } else {
            (style.BorderStyle, style.BackColour, style.Shadow) =
                (1, rgba(self.behind(), shade), shadow);
        }
        style.MarginV = (self.height.clamp(0.0, 0.9) * 1080.0).round() as c_int;
    }

    /// The box as it's drawn over a picture `frame_height` pixels tall.
    pub(crate) fn panel(&self, frame_height: u32) -> Option<Panel> {
        let colour = self.box_colour()?;
        let pixels = f64::from(frame_height) / 1080.0 * self.scale;
        Some(Panel {
            colour,
            wider: (WIDER * pixels).round() as i32,
            corner: CORNER * pixels,
        })
    }
}

/// A colour as libass keeps them: red, green, blue, and how see-through it is.
fn rgba([r, g, b]: [u8; 3], opacity: f64) -> u32 {
    let clear = 255 - (opacity.clamp(0.0, 1.0) * 255.0).round() as u8;
    u32::from_be_bytes([r, g, b, clear])
}

pub(crate) struct Panel {
    colour: u32,
    /// How much further it reaches to the left and right than libass draws it, in pixels.
    pub wider: i32,
    corner: f64,
}

impl Panel {
    /// Whether one of libass's pictures is the box: its colour, and solid from corner to corner
    /// (a letter's or a shadow's corners are empty).
    ///
    /// # Safety
    /// The image must still be valid, with a bitmap.
    pub(crate) unsafe fn is_box(&self, image: &sys::ASS_Image) -> bool {
        let (w, h, stride) = (image.w as usize, image.h as usize, image.stride as usize);
        // SAFETY: each of the `h` rows holds `w` bytes, `stride` apart.
        let at = |x: usize, y: usize| unsafe { *image.bitmap.add(y * stride + x) };
        image.color == self.colour
            && [at(0, 0), at(w - 1, 0), at(0, h - 1), at(w - 1, h - 1)] == [255; 4]
    }

    /// How much of a pixel the box covers: all of it, except around its round corners.
    pub(crate) fn coverage(&self, x: usize, y: usize, width: usize, height: usize) -> u8 {
        let r = self.corner.min(width as f64 / 2.0).min(height as f64 / 2.0);
        let into = |at: usize, length: usize| {
            let at = at as f64 + 0.5;
            (r - at).max(at - (length as f64 - r)).max(0.0)
        };
        let (dx, dy) = (into(x, width), into(y, height));
        if dx == 0.0 || dy == 0.0 {
            return 255;
        }
        ((r - dx.hypot(dy) + 0.5).clamp(0.0, 1.0) * 255.0).round() as u8
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{Bitmap, Format, Subtitles};

    fn drawn(look: Option<&Look>, text: &str) -> Bitmap {
        let mut subs = Subtitles::new(Format::Srt, b"").unwrap();
        subs.set_frame_size((1920, 1080), (1920, 1080));
        subs.add_packet(text.as_bytes(), 0, 2_000);
        if let Some(look) = look {
            subs.set_look(look);
        }
        subs.render(500).bitmap.expect("on screen").clone()
    }

    fn has(bitmap: &Bitmap, bgra: [u8; 4]) -> bool {
        bitmap.pixels.as_chunks::<4>().0.contains(&bgra)
    }

    /// The lowest row with letters in it (their colour, solid), from the top of the picture.
    fn foot(bitmap: &Bitmap, bgra: [u8; 4]) -> i32 {
        let row = bitmap
            .pixels
            .chunks(bitmap.width as usize * 4)
            .rposition(|row| row.as_chunks::<4>().0.contains(&bgra));
        bitmap.y + row.expect("letters") as i32
    }

    const WHITE: [u8; 4] = [255; 4];

    #[test]
    fn the_default_look_is_the_one_in_the_header() {
        let line = "Is this the last ferry?\nIt is.";
        assert!(drawn(None, line) == drawn(Some(&Look::default()), line));
    }

    #[test]
    fn colour_font_and_height_change_what_is_drawn() {
        let line = "Is this the last ferry?";
        let standard = drawn(None, line);
        let yellow = drawn(
            Some(&Look {
                colour: [255, 214, 10],
                ..Look::default()
            }),
            line,
        );
        assert!(has(&yellow, [10, 214, 255, 255]) && !has(&yellow, WHITE));
        assert_eq!(yellow.width, standard.width);
        let georgia = drawn(
            Some(&Look {
                font: "Georgia".into(),
                ..Look::default()
            }),
            line,
        );
        assert_ne!(georgia.width, standard.width);
        let higher = drawn(
            Some(&Look {
                height: 0.3,
                ..Look::default()
            }),
            line,
        );
        let risen = foot(&standard, WHITE) - foot(&higher, WHITE);
        assert_eq!(risen, 324 - 64, "from 64 lines up to 30% of 1080");
    }

    #[test]
    fn a_line_on_screen_moves_with_the_height() {
        let mut subs = Subtitles::new(Format::Srt, b"").unwrap();
        subs.set_frame_size((1920, 1080), (1920, 1080));
        subs.add_packet(b"Is this the last ferry?", 0, 2_000);
        let mut foot_at = |height: f64| {
            subs.set_look(&Look {
                height,
                ..Look::default()
            });
            foot(subs.render(500).bitmap.expect("on screen"), WHITE)
        };
        let feet = [64.0, 324.0, 540.0, 64.0].map(|up| foot_at(up / 1080.0));
        assert_eq!(
            [feet[0] - feet[1], feet[0] - feet[2], feet[3]],
            [260, 476, feet[0]]
        );
    }

    #[test]
    fn a_box_stands_behind_both_lines_with_round_corners() {
        let look = Look {
            panel: 1.0,
            ..Look::default()
        };
        let boxed = drawn(Some(&look), "Is this the last ferry?\nIt is.");
        let (w, h) = (boxed.width as usize, boxed.height as usize);
        let alpha = |x: usize, y: usize| boxed.pixels[(y * w + x) * 4 + 3];
        assert_eq!([alpha(0, 0), alpha(w - 1, h - 1)], [0, 0], "round corners");
        for (x, y) in [(w / 2, 0), (0, h / 2), (w - 1, h / 2), (w / 2, h - 1)] {
            assert_eq!(alpha(x, y), 255, "solid at {x}, {y} of {w} x {h}");
        }
        let half = drawn(Some(&Look { panel: 0.5, ..look }), "It is.");
        let middle = (half.height as usize / 2) * half.width as usize * 4;
        assert_eq!(half.pixels[middle..middle + 4], [0, 0, 0, 128]);
    }

    #[test]
    fn black_letters_get_a_light_edge() {
        let look = Look {
            colour: [0; 3],
            ..Look::default()
        };
        assert!(has(&drawn(Some(&look), "It is."), WHITE));
    }
}
