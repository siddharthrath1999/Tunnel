//! SubRip (SRT) text to ASS, so one renderer draws both. SRT carries plain
//! text with a few HTML-like tags; it gets Tunnel's default style.

/// The ASS header SRT tracks are rendered with: white text with a soft black
/// outline and shadow, about 6% of the picture height, bottom centre.
pub const SRT_HEADER: &str = "[Script Info]\n\
ScriptType: v4.00+\n\
PlayResX: 1920\n\
PlayResY: 1080\n\
ScaledBorderAndShadow: yes\n\
WrapStyle: 0\n\
\n\
[V4+ Styles]\n\
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding\n\
Style: Default,Helvetica Neue,64,&H00FFFFFF,&H000000FF,&H00000000,&H80000000,0,0,0,0,100,100,0,0,1,3,1.5,2,96,96,64,1\n\
\n\
[Events]\n\
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n";

/// Converts one SRT cue's text to ASS event text: line breaks become `\N`,
/// and `<i>`, `<b>`, `<u>`, `<s>` and `<font color="…">` become ASS overrides.
/// Other tags are dropped.
pub fn srt_to_ass_text(text: &str) -> String {
    let text = text.trim_matches(|c| c == '\r' || c == '\n');
    let mut out = String::with_capacity(text.len() + 16);
    let mut rest = text;
    while let Some(c) = rest.chars().next() {
        if c == '<'
            && let Some(end) = rest.find('>')
        {
            out.push_str(&tag_to_ass(&rest[1..end]));
            rest = &rest[end + 1..];
            continue;
        }
        match c {
            '\r' => {}
            '\n' => out.push_str("\\N"),
            _ => out.push(c),
        }
        rest = &rest[c.len_utf8()..];
    }
    out
}

fn tag_to_ass(tag: &str) -> String {
    let tag = tag.trim();
    let lower = tag.to_ascii_lowercase();
    match lower.as_str() {
        "i" => "{\\i1}".into(),
        "/i" => "{\\i0}".into(),
        "b" => "{\\b1}".into(),
        "/b" => "{\\b0}".into(),
        "u" => "{\\u1}".into(),
        "/u" => "{\\u0}".into(),
        "s" => "{\\s1}".into(),
        "/s" => "{\\s0}".into(),
        "/font" => "{\\c}".into(),
        _ if lower.starts_with("font") => font_colour(tag).unwrap_or_default(),
        _ => String::new(),
    }
}

/// `font color="#RRGGBB"` (or without quotes or `#`) as an ASS colour override.
fn font_colour(tag: &str) -> Option<String> {
    let lower = tag.to_ascii_lowercase();
    let at = lower.find("color=")? + "color=".len();
    let value: String = tag[at..]
        .trim_start_matches(['"', '\'', '#'])
        .chars()
        .take_while(char::is_ascii_hexdigit)
        .collect();
    if value.len() != 6 {
        return None;
    }
    let (r, g, b) = (&value[0..2], &value[2..4], &value[4..6]);
    let bgr = format!("{b}{g}{r}").to_ascii_uppercase();
    Some(format!("{{\\c&H{bgr}&}}"))
}

#[cfg(test)]
mod tests {
    use super::srt_to_ass_text;

    #[test]
    fn tags_and_line_breaks() {
        assert_eq!(
            srt_to_ass_text("<i>Hello</i>\r\n<b>there</b>\n"),
            "{\\i1}Hello{\\i0}\\N{\\b1}there{\\b0}"
        );
        assert_eq!(
            srt_to_ass_text("<font color=\"#ff8000\">Warm</font> words"),
            "{\\c&H0080FF&}Warm{\\c} words"
        );
        assert_eq!(srt_to_ass_text("a <span>b</span> < c"), "a b < c");
    }
}
