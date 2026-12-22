use crate::{ascii_eq, find, js_space, starts, tag_end, word};

pub fn heading_end(prefix: &[u16], title: &[u16], length: usize) -> usize {
    let identity = |c: &u16| {
        if js_space(*c) || *c == 0x200b { None }
        else { Some(if *c == 0xff1a { 58 } else { *c }) }
    };
    let mut expected = title.iter().filter_map(identity).peekable();
    if expected.peek().is_none() { return 0; }
    let mut offset = 0;
    for line in prefix[..prefix.len().min(1024)].split(|&c| c == 10) {
        for value in line.iter().filter_map(identity) {
            if expected.next() != Some(value) { return 0; }
        }
        offset += line.len() + 1;
        if expected.peek().is_none() {
            let end = length.min(offset);
            return if end < length && prefix.get(end - 1) != Some(&10) { 0 } else { end };
        }
    }
    0
}

// Each part supplies heading inset, measured height, and trailing gap.
// Keep the final paragraph together when it fits, otherwise pair the card with its last line.
fn tail_group(rows: &[f64], start: usize, card: f64, height: f64) -> (usize, f64) {
    if card <= 0.0 || rows.is_empty() { return (usize::MAX, 0.0); }
    let last = rows.len() / 3 - 1;
    let mut total = card + rows[last * 3 + 1];
    for i in (start..last).rev() {
        total += rows[i * 3 + 1] + rows[i * 3 + 2];
        if total > height { return (last, card + rows[last * 3 + 1]); }
    }
    (start, total)
}

pub fn flow(parts: &[f64], height: f64, tail_start: usize, card: f64) -> Vec<f64> {
    let mut out = Vec::new();
    let (mut used, mut gap) = (0.0, 0.0);
    let (group, total) = tail_group(parts, tail_start, card, height);
    for (i, part) in parts.chunks_exact(3).enumerate() {
        let required = if i == group { total } else { part[1] };
        let split = i > 0 && used + gap + part[0] + required > height.max(1.0);
        if split { used = 0.0; gap = 0.0; }
        let spacing = gap + part[0];
        used += spacing + part[1];
        out.extend([if split { 1.0 } else { 0.0 }, spacing, used]);
        gap = part[2];
    }
    out
}

// Each row contains the column index, occupied height and body line count of a text block.
// Return the gap before the block, its height increase and the extra distance per line.
pub fn bottom_alignment(parts: &[f64], height: f64) -> Vec<f64> {
    let mut out = Vec::with_capacity(parts.len());
    let mut rows = parts.chunks_exact(3).peekable();
    while let Some(first) = rows.next() {
        let start = out.len();
        let mut lines = first[2];
        out.extend([0.0, first[2] - 1.0, 0.0]);
        while let Some(part) = rows.next_if(|part| part[0] == first[0]) {
            lines += part[2];
            out.extend([1.0, part[2] - 1.0, 0.0]);
        }
        let step = if lines > 1.0 { (height - first[1]).max(0.0) / (lines - 1.0) } else { 0.0 };
        for row in out[start..].chunks_exact_mut(3) {
            row[0] *= step;
            row[1] *= step;
            row[2] = step;
        }
    }
    out
}

// Pages and dialogue spans use display UTF-16 offsets. Geometry rows hold top, bottom, comment extra.
pub fn page_layout(pages: &[u32], ranges: &[u32], lines: &[f64], geometry: &[f64],
    indents: &[u32], display_len: u32, source_len: u32, stacked: bool) -> Vec<f64> {
    let mut paragraphs = indents.chunks_exact(3).peekable();
    let mut current = None;
    let mut source = |offset: u32| {
        while paragraphs.peek().is_some_and(|p| p[2] <= offset) { current = paragraphs.next(); }
        match current {
            _ if offset == 0 => 0,
            _ if offset == display_len => source_len,
            Some(p) if offset - p[2] < 2 => p[0],
            Some(p) => source_len.min(p[1].saturating_add(offset - p[2] - 2)),
            None => source_len.min(offset),
        }
    };
    let mut out = Vec::new();
    let (mut line, mut dialogue) = (0, 0);
    let count = lines.len().min(geometry.len()) / 3;
    for page in pages.chunks_exact(2) {
        let (start, end) = (page[0], page[1]);
        let first = line;
        let top = if line < count { geometry[line * 3] } else { 0.0 };
        let (mut shift, mut gap, mut bottom) = (0.0, 0.0, top);
        let header = out.len();
        out.extend([source(start) as f64, source(end) as f64, first as f64, 0.0, top, 0.0, 0.0, 0.0]);
        while line < count && lines[line * 3] < end as f64 {
            let at = line * 3;
            out.push(if stacked { shift - (geometry[at] - top) } else { shift });
            bottom = geometry[at + 1];
            gap = lines[at + 2];
            shift += gap + if stacked { lines[at + 1] } else { geometry[at + 2] };
            line += 1;
        }
        out[header + 3] = line as f64;
        out[header + 5] = (if stacked { shift } else { bottom - top + shift }) - gap;
        out[header + 6] = gap;
        while dialogue + 1 < ranges.len() && ranges[dialogue + 1] <= start { dialogue += 2; }
        for range in ranges[dialogue..].chunks_exact(2) {
            if range[0] >= end { break; }
            out.extend([range[0].saturating_sub(start) as f64, range[1].min(end).saturating_sub(start) as f64]);
            out[header + 7] += 1.0;
        }
    }
    out
}

/// One packed row per system-measured line: UTF-16 start, height, paragraph gap.
pub fn page_ends(lines: &[f64], length: u32, height: f64, heading: f64, tail_offset: u32, card: f64) -> Vec<u32> {
    let mut ends = Vec::new();
    let mut start = 0;
    let mut used = heading;
    let mut spacing = 0.0;
    let height = height.max(1.0);
    let first = lines.chunks_exact(3).rposition(|line| line[0] <= tail_offset as f64).unwrap_or(0);
    let (group, total) = tail_group(lines, first, card, height);
    for (i, line) in lines.chunks_exact(3).enumerate() {
        let offset = (line[0] as u32).min(length);
        let required = if i == group { total } else { line[1] };
        if used > 0.0 && used + spacing + required > height && (i == 0 || offset > start) {
            if offset > start {
                ends.push(offset);
                start = offset;
            }
            used = 0.0;
            spacing = 0.0;
        }
        used += spacing + line[1];
        spacing = line[2];
    }
    if start < length || ends.is_empty() { ends.push(length); }
    ends
}

/// Map measured line starts to source UTF-16 positions in one ordered pass.
/// Each indent contains the paragraph start, body start and display start.
pub fn scroll_offsets(lines: &[f64], indents: &[u32]) -> Vec<u32> {
    let mut paragraphs = indents.chunks_exact(3).peekable();
    let mut current = None;
    let mut offsets = Vec::with_capacity(lines.len() / 3);
    for line in lines.chunks_exact(3) {
        let start = line[0] as u32;
        while paragraphs.peek().is_some_and(|p| p[2] <= start) {
            current = paragraphs.next();
        }
        let source = match current {
            _ if start == 0 => 0,
            Some(p) if start - p[2] < 2 => p[0],
            Some(p) => p[1] + (start - p[2] - 2),
            None => start,
        };
        offsets.push(source);
    }
    offsets
}

const BLOCKS: &[&[u8]] = &[b"p", b"div", b"section", b"article", b"li",
    b"h1", b"h2", b"h3", b"h4", b"h5", b"h6"];

/// Return half-open UTF-16 offsets for closed dialogue spans in reading order.
pub fn dialogue_offsets(text: &[u16], pairs: &[u16]) -> Vec<u32> {
    let mut ranges = Vec::new();
    let mut open = None;
    for (index, &unit) in text.iter().enumerate() {
        if let Some((start, closing)) = open {
            if unit == closing {
                ranges.extend([start, index as u32 + 1]);
                open = None;
            }
        } else if let Some(pair) = pairs.chunks_exact(2).find(|pair| pair[0] == unit) {
            open = Some((index as u32, pair[1]));
        }
    }
    ranges
}

// Each stage starts with its edit count, then input and display half-open ranges.
pub fn replace_literals(raw: &[u16], rules: &[&[u16]]) -> Option<Display> {
    let deadline = std::time::Instant::now() + std::time::Duration::from_millis(1000);
    let mut text = raw.to_vec();
    let mut output = Vec::new();
    let mut ranges = Vec::new();
    for rule in rules.chunks_exact(2) {
        let (pattern, replacement) = (rule[0], rule[1]);
        if pattern.is_empty() || std::time::Instant::now() >= deadline { return None; }
        let prefix = crate::search_prefix(pattern);
        let stage = ranges.len();
        ranges.push(0);
        output.clear();
        let (mut cursor, mut matched, mut i) = (0, 0, 0);
        while i < text.len() {
            if i % 4096 == 0 && std::time::Instant::now() >= deadline { return None; }
            // Treat the reader's embedded image marker as an indivisible token.
            if text[i] == 0xfff9 {
                let mut end = i + 1;
                while end < text.len() && end - i <= 1024 && !matches!(text[end], 0xfff9 | 0xfffb | 10) {
                    end += 1;
                }
                if end > i + 1 && text.get(end) == Some(&0xfffb) {
                    matched = 0;
                    i = end + 1;
                    continue;
                }
            }
            let c = text[i];
            while matched > 0 && c != pattern[matched] { matched = prefix[matched - 1]; }
            if c == pattern[matched] { matched += 1; }
            i += 1;
            if matched != pattern.len() { continue; }
            let start = i - matched;
            output.extend_from_slice(&text[cursor..start]);
            let display = output.len();
            output.extend_from_slice(replacement);
            ranges[stage] += 1;
            ranges.extend([start as u32, i as u32, display as u32, output.len() as u32]);
            if ranges[stage] > 50_000 || output.len() > 2_097_152 { return None; }
            cursor = i;
            matched = 0;
        }
        if ranges[stage] == 0 {
            ranges.pop();
        } else {
            output.extend_from_slice(&text[cursor..]);
            std::mem::swap(&mut text, &mut output);
        }
        if text.len() > 2_097_152 || text.len() + ranges.len() * 4 > 8 * 1024 * 1024 { return None; }
    }
    Some(Display { text, indents: ranges })
}

pub fn trim(text: &[u16]) -> &[u16] {
    let start = text.iter().position(|&c| !js_space(c)).unwrap_or(text.len());
    let end = text.iter().rposition(|&c| !js_space(c)).map_or(start, |i| i + 1);
    &text[start..end]
}

fn tag_name(tag: &[u16], names: &[&[u8]]) -> Option<usize> {
    names.iter().find_map(|name| tag.get(..name.len())
        .filter(|prefix| ascii_eq(prefix, name)).map(|_| name.len()))
}

fn html_blocks(input: &[u16]) -> bool {
    for (at, &c) in input.iter().enumerate() {
        if c != 60 { continue; }
        let closing = input.get(at + 1) == Some(&47);
        let first = at + if closing { 2 } else { 1 };
        let rest = &input[first..];
        let length = tag_name(rest, BLOCKS).or_else(|| {
            if !closing && starts(rest, 0, b"br") { Some(2) } else { None }
        });
        if let Some(length) = length {
            let after = first + length;
            if closing {
                let end = input[after..].iter().position(|&v| !js_space(v)).map(|n| after + n);
                if end.is_some_and(|n| input[n] == 62) { return true; }
            } else if input.get(after) == Some(&62) || input.get(after..after + 2) == Some(&[47, 62]) ||
                (input.get(after).is_some_and(|&v| js_space(v)) && tag_end(input, after).is_some()) {
                return true;
            }
        }
    }
    false
}

fn remove_spans(input: &mut Vec<u16>, opening: &[u8], closing: &[u8]) {
    let mut written = 0;
    let mut at = 0;
    while at < input.len() {
        if starts(input, at, opening) {
            if let Some(end) = find(input, at + opening.len(), closing) {
                at = end + closing.len();
                continue;
            }
        }
        input[written] = input[at];
        written += 1;
        at += 1;
    }
    input.truncate(written);
}

fn replace_tags(input: &mut Vec<u16>, phase: u8) {
    let mut written = 0;
    let mut at = 0;
    while at < input.len() {
        if input[at] == 60 {
            if let Some(end) = tag_end(input, at + 1) {
                let tag = &input[at + 1..end - 1];
                let matched = match phase {
                    0 => tag_name(tag, &[b"br"]).is_some_and(|n| {
                        let rest = &tag[n..];
                        let rest = if rest.last() == Some(&47) { &rest[..rest.len() - 1] } else { rest };
                        rest.iter().all(|&c| js_space(c))
                    }),
                    1 => tag.first() == Some(&47) && tag_name(&tag[1..], BLOCKS)
                        .is_some_and(|n| tag[n + 1..].iter().all(|&c| js_space(c))),
                    2 => tag_name(tag, BLOCKS).is_some_and(|n| tag.get(n).is_none_or(|&c| !word(c))),
                    _ => !tag.is_empty(),
                };
                if matched {
                    if phase < 3 { input[written] = 10; written += 1; }
                    at = end;
                    continue;
                }
            }
        }
        input[written] = input[at];
        written += 1;
        at += 1;
    }
    input.truncate(written);
}

fn replace_entities(input: &mut Vec<u16>, patterns: &[&[u8]], replacement: u16) {
    let mut at = 0;
    let mut written = 0;
    while at < input.len() {
        let length = if input[at] == 38 {
            patterns.iter().find(|pattern| starts(input, at, pattern)).map(|pattern| pattern.len())
        } else { None };
        input[written] = if length.is_some() { replacement } else { input[at] };
        written += 1;
        at += length.unwrap_or(1);
    }
    input.truncate(written);
}

/// Keep the reader's staged HTML and entity semantics in UTF-16 coordinates.
pub fn normalize(input: &[u16]) -> Vec<u16> {
    let mut value = Vec::with_capacity(input.len());
    let mut at = 0;
    while at < input.len() {
        let c = input[at];
        at += 1;
        match c {
            13 => { if input.get(at) == Some(&10) { at += 1; } value.push(10); }
            0x200b | 0xfeff => {}
            _ => value.push(c),
        }
    }
    let entities = value.contains(&38);
    if entities { replace_entities(&mut value, &[b"&nbsp;", b"&#160;"], 32); }
    if html_blocks(&value) {
        for (opening, closing) in [(b"<!--".as_slice(), b"-->".as_slice()),
            (b"<script", b"</script>"), (b"<style", b"</style>")] {
            remove_spans(&mut value, opening, closing);
        }
        for phase in 0..4 { replace_tags(&mut value, phase); }
    }
    if entities {
        for (patterns, replacement) in [(&[b"&quot;".as_slice()][..], 34),
            (&[b"&#39;".as_slice(), b"&apos;"][..], 39), (&[b"&lt;".as_slice()][..], 60),
            (&[b"&gt;".as_slice()][..], 62), (&[b"&amp;".as_slice()][..], 38)] {
            replace_entities(&mut value, patterns, replacement);
        }
    }
    let mut written = 0;
    let mut newlines = 0;
    for at in 0..value.len() {
        let c = value[at];
        if c == 10 {
            while written > 0 && matches!(value[written - 1], 32 | 9) { written -= 1; }
            newlines += 1;
            if newlines <= 2 { value[written] = 10; written += 1; }
        } else if (c == 32 || c == 9) && written > 0 && value[written - 1] == 10 {
        } else {
            value[written] = c;
            written += 1;
            if c != 32 && c != 9 { newlines = 0; }
        }
    }
    value.truncate(written);
    let start = value.iter().position(|&c| !js_space(c)).unwrap_or(value.len());
    let end = value.iter().rposition(|&c| !js_space(c)).map_or(start, |i| i + 1);
    value.copy_within(start..end, 0);
    value.truncate(end - start);
    value
}

pub struct Display {
    pub text: Vec<u16>,
    pub indents: Vec<u32>,
}

pub fn indent(input: &[u16], hidden_prefix: usize) -> Display {
    let mut result = Display { text: Vec::with_capacity(input.len()), indents: Vec::new() };
    let mut source_start = 0;
    for paragraph in input.split(|&c| c == 10) {
        let leading = paragraph.iter().position(|&c| !js_space(c)).unwrap_or(paragraph.len());
        if source_start >= hidden_prefix && leading < paragraph.len() {
            if !result.indents.is_empty() { result.text.push(10); }
            result.indents.extend_from_slice(&[source_start as u32, (source_start + leading) as u32,
                result.text.len() as u32]);
            result.text.extend_from_slice(&[0x3000, 0x3000]);
            result.text.extend_from_slice(&paragraph[leading..]);
        }
        source_start += paragraph.len() + 1;
    }
    result
}
