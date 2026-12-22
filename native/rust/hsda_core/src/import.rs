use hsda_text_core::js_space;

pub fn sections(text: &[u16]) -> Vec<u32> {
    let mut ends = Vec::new();
    let mut start = 0;
    while start < text.len() {
        let mut end = text.len().min(start + 32000);
        if end < text.len() {
            if let Some(pos) = (start + 16001..=end).rev().find(|&i| text[i] == 10) { end = pos; }
            if (0xd800..=0xdbff).contains(&text[end - 1]) { end -= 1; }
            if let Some(image) = (start..end).rev().find(|&i| text[i] == 0xfff9) {
                if let Some(length) = text[image..].iter().position(|&c| c == 0xfffb) {
                    if image + length >= end { end = if image > start { image } else { image + length + 1 }; }
                }
            }
        }
        ends.push(end as u32);
        start = end;
    }
    ends
}

fn starts(text: &[u16], name: &[u8]) -> bool {
    text.len() >= name.len() && text.iter().zip(name).all(|(&a, &b)| a == b as u16 ||
        (b.is_ascii_lowercase() && a == b.to_ascii_uppercase() as u16))
}

fn attr(tag: &[u16], names: &[&[u8]]) -> Option<(usize, usize)> {
    for i in 1..tag.len() {
        if !js_space(tag[i - 1]) { continue; }
        let Some(name) = names.iter().find(|n| starts(&tag[i..], n)) else { continue };
        let mut at = i + name.len();
        while at < tag.len() && js_space(tag[at]) { at += 1; }
        if tag.get(at) != Some(&61) { continue; }
        at += 1;
        while at < tag.len() && js_space(tag[at]) { at += 1; }
        if !matches!(tag.get(at), Some(34 | 39)) { continue; }
        let from = at + 1;
        if let Some(len) = tag[from..].iter().position(|&c| matches!(c, 34 | 39)) {
            if len > 0 { return Some((from, from + len)); }
        }
    }
    None
}

// Each row contains two UTF-16 spans: tag and URL for EPUB, source ID and base-32 digits for KF8.
pub fn images(html: &[u16], hybrid: bool) -> Vec<u32> {
    let mut rows = Vec::new();
    let mut cursor = 0;
    while let Some(delta) = html[cursor..].iter().position(|&c| c == 60) {
        let start = cursor + delta;
        cursor = start + 1;
        let tail = &html[cursor..];
        let len = if starts(tail, b"img") { 3 } else if starts(tail, b"image") { 5 } else { continue };
        if matches!(tail.get(len), Some(48..=57 | 65..=90 | 97..=122 | 95)) { continue; }
        let Some(close) = tail.iter().position(|&c| c == 62) else { break };
        cursor += close + 1;
        let tag = &html[start..cursor];
        let url = attr(tag, &[b"src", b"href", b"xlink:href"]);
        if hybrid {
            let Some((a, b)) = attr(tag, &[b"amzn-src-id"]) else { continue };
            let Some((from, to)) = url else { continue };
            if !starts(&tag[from..to], b"kindle:embed:") { continue; }
            let digits = from + 13;
            let mut end = digits;
            while end < to && matches!(tag[end], 48..=57 | 65..=86 | 97..=118) { end += 1; }
            if end > digits && (end == to || tag[end] == 63) {
                rows.extend([a, b, digits, end].map(|v| (start + v) as u32));
            }
        } else {
            let (from, to) = url.unwrap_or_default();
            rows.extend([start, cursor, start + from, start + to].map(|v| v as u32));
        }
    }
    rows
}
