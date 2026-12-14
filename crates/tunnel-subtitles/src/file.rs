//! Reading a whole subtitle file the viewer has: SRT, WebVTT or ASS/SSA, as
//! text already turned into UTF-8. Each line becomes an event with its start
//! and end in milliseconds, ready for the same libass track embedded
//! subtitles use.

/// What a file holds.
#[derive(Debug, PartialEq)]
pub enum Parsed {
    /// An ASS or SSA script: everything but its Dialogue lines (script info,
    /// styles, fonts and the events' Format line), and each Dialogue line as
    /// a Matroska block (ReadOrder, Layer, Style, Name, MarginL, MarginR,
    /// MarginV, Effect, Text).
    Ass { header: String, events: Vec<Event> },
    /// SRT or WebVTT: plain lines with simple tags.
    Srt(Vec<Event>),
}

#[derive(Debug, PartialEq)]
pub struct Event {
    pub start_ms: i64,
    pub end_ms: i64,
    pub text: String,
}

pub fn parse(text: &str) -> Parsed {
    let text = text
        .trim_start_matches('\u{feff}')
        .replace("\r\n", "\n")
        .replace('\r', "\n");
    if text
        .lines()
        .any(|line| line.trim().eq_ignore_ascii_case("[events]"))
    {
        parse_ass(&text)
    } else {
        Parsed::Srt(parse_srt(&text))
    }
}

fn parse_ass(text: &str) -> Parsed {
    let mut header = String::new();
    let mut events = Vec::new();
    for line in text.lines() {
        let Some(rest) = line.strip_prefix("Dialogue:") else {
            if !line.starts_with("Comment:") {
                header.push_str(line);
                header.push('\n');
            }
            continue;
        };
        // Layer (or SSA's Marked), Start, End, Style, Name, MarginL, MarginR,
        // MarginV, Effect, Text: the order every ASS and SSA writer uses.
        let fields: Vec<&str> = rest.trim_start().splitn(10, ',').collect();
        if fields.len() < 10 {
            continue;
        }
        let (Some(start_ms), Some(end_ms)) = (ass_time(fields[1]), ass_time(fields[2])) else {
            continue;
        };
        let layer = if fields[0].trim_start().starts_with("Marked") {
            "0"
        } else {
            fields[0].trim()
        };
        let block = format!(
            "{},{},{},{},{},{},{},{},{}",
            events.len(),
            layer,
            fields[3],
            fields[4],
            fields[5],
            fields[6],
            fields[7],
            fields[8],
            fields[9]
        );
        events.push(Event {
            start_ms,
            end_ms: end_ms.max(start_ms),
            text: block,
        });
    }
    Parsed::Ass { header, events }
}

/// "0:01:02.50" (hours, minutes, seconds and hundredths).
fn ass_time(text: &str) -> Option<i64> {
    let mut parts = text.trim().split(':');
    let hours: i64 = parts.next()?.trim().parse().ok()?;
    let minutes: i64 = parts.next()?.trim().parse().ok()?;
    let seconds: f64 = parts.next()?.trim().parse().ok()?;
    Some(hours * 3_600_000 + minutes * 60_000 + (seconds * 1000.0).round() as i64)
}

fn parse_srt(text: &str) -> Vec<Event> {
    let mut events = Vec::new();
    for block in text.split("\n\n") {
        let lines: Vec<&str> = block.lines().collect();
        let Some(timing) = lines.iter().position(|line| line.contains("-->")) else {
            continue;
        };
        let mut ends = lines[timing].splitn(2, "-->");
        let (Some(start), Some(end)) = (ends.next(), ends.next()) else {
            continue;
        };
        // WebVTT puts cue settings after the end time.
        let end = end.split_whitespace().next().unwrap_or("");
        let (Some(start_ms), Some(end_ms)) = (srt_time(start), srt_time(end)) else {
            continue;
        };
        let text = lines[timing + 1..]
            .iter()
            .map(|line| line.trim_end())
            .collect::<Vec<_>>()
            .join("\n");
        if text.trim().is_empty() {
            continue;
        }
        events.push(Event {
            start_ms,
            end_ms: end_ms.max(start_ms),
            text,
        });
    }
    events.sort_by_key(|e| e.start_ms);
    events
}

/// "00:01:02,500", "01:02.500" (WebVTT may leave the hours out) or with a dot.
fn srt_time(text: &str) -> Option<i64> {
    let text = text.trim().replace(',', ".");
    let parts: Vec<&str> = text.split(':').collect();
    let (hours, minutes, seconds) = match parts.as_slice() {
        [h, m, s] => (
            h.parse::<i64>().ok()?,
            m.parse::<i64>().ok()?,
            s.parse::<f64>().ok()?,
        ),
        [m, s] => (0, m.parse::<i64>().ok()?, s.parse::<f64>().ok()?),
        _ => return None,
    };
    Some(hours * 3_600_000 + minutes * 60_000 + (seconds * 1000.0).round() as i64)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_srt() {
        let text = "\u{feff}1\r\n00:00:03,000 --> 00:00:05,402\r\nYou owe me an explanation\r\nand a new coat.\r\n\r\n2\r\n00:00:08,027 --> 00:00:10,555\r\n<i>The market</i> sells apples.\r\n";
        let Parsed::Srt(events) = parse(text) else {
            panic!("not read as SRT")
        };
        assert_eq!(events.len(), 2);
        assert_eq!((events[0].start_ms, events[0].end_ms), (3_000, 5_402));
        assert_eq!(events[0].text, "You owe me an explanation\nand a new coat.");
        assert_eq!(events[1].text, "<i>The market</i> sells apples.");
    }

    #[test]
    fn reads_webvtt() {
        let text =
            "WEBVTT\n\nNOTE made by hand\n\n01:02.500 --> 01:04.000 align:start\nHello there.\n";
        let Parsed::Srt(events) = parse(text) else {
            panic!("not read as WebVTT")
        };
        assert_eq!(events.len(), 1);
        assert_eq!((events[0].start_ms, events[0].end_ms), (62_500, 64_000));
        assert_eq!(events[0].text, "Hello there.");
    }

    #[test]
    fn reads_ass() {
        let text = "[Script Info]\nScriptType: v4.00+\n\n[V4+ Styles]\nFormat: Name, Fontname\nStyle: Default,Arial\n\n[Events]\nFormat: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\nComment: 0,0:00:00.00,0:00:01.00,Default,,0,0,0,,note\nDialogue: 0,0:00:01.50,0:00:04.00,Default,,0,0,0,,Hello, {\\i1}world{\\i0}\n";
        let Parsed::Ass { header, events } = parse(text) else {
            panic!("not read as ASS")
        };
        assert!(header.contains("[V4+ Styles]") && header.contains("Format: Layer"));
        assert!(!header.contains("Dialogue:") && !header.contains("Comment:"));
        assert_eq!(events.len(), 1);
        assert_eq!((events[0].start_ms, events[0].end_ms), (1_500, 4_000));
        assert_eq!(
            events[0].text,
            "0,0,Default,,0,0,0,,Hello, {\\i1}world{\\i0}"
        );
    }

    #[test]
    fn skips_what_isnt_a_cue() {
        let Parsed::Srt(events) = parse("not a subtitle file\n\nat all\n") else {
            panic!()
        };
        assert!(events.is_empty());
    }
}
