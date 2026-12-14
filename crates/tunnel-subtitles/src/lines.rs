//! Subtitle lines as plain text, for translating them on the Mac (decision
//! D35): from a file the viewer has, or packet by packet from a film's own
//! text subtitle stream. Styling, positions and drawings are dropped; line
//! breaks stay as `\n`. Words a styled track draws more than once (one line
//! in several layers, or a sign redrawn frame by frame) are kept once.

use crate::file::{Parsed, parse};

/// One line of subtitles as plain text, with its start and end in ms.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Line {
    pub start_ms: i64,
    pub end_ms: i64,
    pub text: String,
}

/// Lines gathered from a file or a stream.
#[derive(Debug, Default)]
pub struct Lines {
    lines: Vec<Line>,
    tidy: bool,
}

impl Lines {
    pub fn new() -> Self {
        Self::default()
    }

    /// Every line of a subtitle file: SRT, WebVTT, ASS or SSA.
    pub fn add_file(&mut self, text: &str) {
        match parse(text) {
            Parsed::Ass { events, .. } => {
                for e in events {
                    self.add_ass_block(e.start_ms, e.end_ms, &e.text);
                }
            }
            Parsed::Srt(events) => {
                for e in events {
                    self.push(e.start_ms, e.end_ms, plain_from_srt(&e.text));
                }
            }
        }
    }

    /// One packet of a film's own subtitle stream. ASS packets are Matroska
    /// blocks (ReadOrder, Layer, Style, Name, MarginL, MarginR, MarginV,
    /// Effect, Text); SRT and WebVTT packets are the line's text.
    pub fn add_packet(&mut self, ass: bool, start_ms: i64, end_ms: i64, data: &[u8]) {
        let text = String::from_utf8_lossy(data);
        if ass {
            self.add_ass_block(start_ms, end_ms, &text);
        } else {
            self.push(start_ms, end_ms, plain_from_srt(&text));
        }
    }

    fn add_ass_block(&mut self, start_ms: i64, end_ms: i64, block: &str) {
        let text = block.splitn(9, ',').nth(8).unwrap_or("");
        self.push(start_ms, end_ms, plain_from_ass(text));
    }

    fn push(&mut self, start_ms: i64, end_ms: i64, text: String) {
        if text.is_empty() {
            return;
        }
        self.lines.push(Line {
            start_ms,
            end_ms: end_ms.max(start_ms),
            text,
        });
        self.tidy = false;
    }

    /// The lines in time order, each kept once.
    pub fn lines(&mut self) -> &[Line] {
        if !self.tidy {
            self.lines.sort_by(|a, b| {
                (a.start_ms, a.end_ms)
                    .cmp(&(b.start_ms, b.end_ms))
                    .then_with(|| a.text.cmp(&b.text))
            });
            let mut kept: Vec<Line> = Vec::with_capacity(self.lines.len());
            for line in self.lines.drain(..) {
                // The same words again while they show, or just after: one
                // line in several layers, or a sign redrawn frame by frame.
                let recent = kept.len().saturating_sub(16);
                if let Some(same) = kept[recent..]
                    .iter_mut()
                    .rev()
                    .find(|k| k.text == line.text && line.start_ms <= k.end_ms + 50)
                {
                    same.end_ms = same.end_ms.max(line.end_ms);
                    continue;
                }
                kept.push(line);
            }
            self.lines = kept;
            self.tidy = true;
        }
        &self.lines
    }
}

/// The words of an ASS event's text: override blocks `{…}` removed, with
/// any drawing they start (`\p1` to `\p0`), `\N` and `\n` as line breaks,
/// `\h` as a space.
pub fn plain_from_ass(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    let mut drawing = false;
    let mut i = 0;
    while i < text.len() {
        let rest = &text[i..];
        if rest.starts_with('{')
            && let Some(close) = rest.find('}')
        {
            if let Some(level) = drawing_level(&rest[1..close]) {
                drawing = level > 0;
            }
            i += close + 1;
            continue;
        }
        if rest.starts_with("\\N") || rest.starts_with("\\n") || rest.starts_with("\\h") {
            if !drawing {
                out.push(if rest.starts_with("\\h") { ' ' } else { '\n' });
            }
            i += 2;
            continue;
        }
        let c = rest.chars().next().unwrap_or(' ');
        if !drawing {
            out.push(c);
        }
        i += c.len_utf8();
    }
    tidy(&out)
}

/// The `\p` level an override block sets last, if it sets one (`\pos` and
/// `\pbo` aren't drawings).
fn drawing_level(block: &str) -> Option<u32> {
    block
        .split('\\')
        .skip(1)
        .filter_map(|tag| tag.strip_prefix('p')?.trim().parse::<u32>().ok())
        .last()
}

/// The words of an SRT or WebVTT line: tags such as `<i>`, `<font …>`,
/// `<c.yellow>` or `<v Name>` removed, ASS overrides some files carry
/// (`{\an8}`) removed, and `&amp;`-style entities written out.
pub fn plain_from_srt(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    let mut i = 0;
    while i < text.len() {
        let rest = &text[i..];
        if (rest.starts_with('<') || rest.starts_with("{\\"))
            && let Some(close) = rest.find(if rest.starts_with('<') { '>' } else { '}' })
        {
            i += close + 1;
            continue;
        }
        let c = rest.chars().next().unwrap_or(' ');
        out.push(c);
        i += c.len_utf8();
    }
    let out = out
        .replace("&lt;", "<")
        .replace("&gt;", ">")
        .replace("&quot;", "\"")
        .replace("&apos;", "'")
        .replace("&#39;", "'")
        .replace("&nbsp;", " ")
        .replace("&lrm;", "")
        .replace("&rlm;", "")
        .replace("&amp;", "&");
    tidy(&out)
}

/// Each line trimmed, runs of spaces made one, empty lines dropped.
fn tidy(text: &str) -> String {
    text.split(['\n', '\r'])
        .map(|line| line.split_whitespace().collect::<Vec<_>>().join(" "))
        .filter(|line| !line.is_empty())
        .collect::<Vec<_>>()
        .join("\n")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ass_text_loses_its_styling() {
        assert_eq!(
            plain_from_ass("{\\an8\\i1}Hello,\\Nworld{\\i0}!"),
            "Hello,\nworld!"
        );
        assert_eq!(plain_from_ass("Wait\\hfor it"), "Wait for it");
        assert_eq!(
            plain_from_ass("{\\pos(10,20)\\pbo5}Sign"),
            "Sign",
            "\\pos and \\pbo aren't drawings"
        );
        assert_eq!(
            plain_from_ass("{\\p1}m 0 0 l 100 0 100 100{\\p0}Shop"),
            "Shop",
            "drawings are dropped"
        );
        assert_eq!(plain_from_ass("{\\k20}Ka{\\k30}ra{\\k25}o"), "Karao");
        assert_eq!(plain_from_ass("  {\\b1}  "), "");
    }

    #[test]
    fn srt_text_loses_its_tags() {
        assert_eq!(
            plain_from_srt("<i>Hello</i>\n<font color=\"#ff0\">there</font>"),
            "Hello\nthere"
        );
        assert_eq!(plain_from_srt("{\\an8}Up top"), "Up top");
        assert_eq!(
            plain_from_srt("<v Roger>Fish &amp; chips &lt;3"),
            "Fish & chips <3"
        );
        assert_eq!(plain_from_srt("- Hi.\n- Hello."), "- Hi.\n- Hello.");
        assert_eq!(plain_from_srt("a < b"), "a < b");
    }

    #[test]
    fn a_file_gives_its_lines_in_order() {
        let mut lines = Lines::new();
        lines.add_file("2\n00:00:05,000 --> 00:00:06,000\nSecond.\n\n1\n00:00:01,000 --> 00:00:02,500\n<i>First</i>\nline.\n");
        let got = lines.lines();
        assert_eq!(got.len(), 2);
        assert_eq!(
            got[0],
            Line {
                start_ms: 1_000,
                end_ms: 2_500,
                text: "First\nline.".into()
            }
        );
        assert_eq!(got[1].text, "Second.");
    }

    #[test]
    fn a_styled_file_keeps_each_line_once() {
        let mut lines = Lines::new();
        lines.add_file(
            "[Script Info]\nScriptType: v4.00+\n\n[Events]\nFormat: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n\
             Dialogue: 1,0:00:01.00,0:00:03.00,Default,,0,0,0,,Two layers\n\
             Dialogue: 0,0:00:01.00,0:00:03.00,Default,,0,0,0,,{\\bord8}Two layers\n\
             Dialogue: 0,0:00:04.00,0:00:04.04,Sign,,0,0,0,,{\\pos(1,1)}Shop\n\
             Dialogue: 0,0:00:04.04,0:00:04.08,Sign,,0,0,0,,{\\pos(2,1)}Shop\n\
             Dialogue: 0,0:00:04.08,0:00:04.12,Sign,,0,0,0,,{\\pos(3,1)}Shop\n\
             Dialogue: 0,0:00:05.00,0:00:06.00,Default,,0,0,0,,{\\p1}m 0 0 l 1 1{\\p0}\n",
        );
        let got = lines.lines();
        assert_eq!(got.len(), 2, "{got:?}");
        assert_eq!((got[0].start_ms, got[0].end_ms), (1_000, 3_000));
        assert_eq!(got[1].text, "Shop");
        assert_eq!(
            (got[1].start_ms, got[1].end_ms),
            (4_000, 4_120),
            "a sign drawn frame by frame is one line"
        );
    }

    #[test]
    fn packets_from_a_stream() {
        let mut lines = Lines::new();
        lines.add_packet(
            true,
            2_000,
            3_000,
            b"1,0,Default,,0,0,0,,Then, {\\i1}later{\\i0}",
        );
        lines.add_packet(false, 0, 1_000, b"<b>First</b>");
        lines.add_packet(false, 1_000, 1_500, b"   ");
        let got = lines.lines();
        assert_eq!(got.len(), 2);
        assert_eq!(got[0].text, "First");
        assert_eq!(
            got[1].text, "Then, later",
            "the text field keeps its commas"
        );
    }
}
