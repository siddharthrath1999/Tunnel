//! Issue #3: a line styled in a font that lacks its characters (a sign in Avenir Next reading
//! 出口) is drawn with a font that has them, not as boxes: macOS's own suggestion for Chinese
//! and Japanese is a font FreeType can't open, so Arial Unicode stands in.
use tunnel_subtitles::{Format, Subtitles};

fn width(font: &str, text: &str) -> u32 {
    let header = format!(
        "[Script Info]\nScriptType: v4.00+\nPlayResX: 1920\nPlayResY: 1080\n\n[V4+ Styles]\nFormat: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding\nStyle: Sign,{font},64,&H00FFFFFF,&H000000FF,&H00000000,&H80000000,0,0,0,0,100,100,0,0,1,0,0,2,10,10,10,1\n\n[Events]\nFormat: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n"
    );
    let mut subs = Subtitles::new(Format::Ass, header.as_bytes()).unwrap();
    subs.set_frame_size((1920, 1080), (1920, 1080));
    subs.add_packet(format!("1,0,Sign,,0,0,0,,{text}").as_bytes(), 0, 2000);
    subs.render(1000).bitmap.map_or(0, |b| b.width)
}

#[test]
fn chinese_and_japanese_in_a_latin_style_are_drawn() {
    if !std::path::Path::new("/System/Library/Fonts/Supplemental/Arial Unicode.ttf").exists() {
        return eprintln!("skipped: no Arial Unicode on this Mac");
    }
    // Drawn with real glyphs, two CJK characters are about as wide as in a font that has them;
    // as boxes or nothing, they're much narrower.
    let sign = width("Avenir Next", "出口");
    let reference = width("Arial Unicode MS", "出口");
    assert!(
        sign > 0 && sign * 10 >= reference * 9,
        "出口 in Avenir Next: {sign} px wide, {reference} px in a font that has it"
    );
}
