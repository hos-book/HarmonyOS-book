use crate::DecodeResult;

fn short(data: &[u8], at: usize) -> usize {
    u16::from_le_bytes([data[at], data[at + 1]]) as usize
}

fn word(data: &[u8], at: usize) -> usize {
    short(data, at) | short(data, at + 2) << 16
}

fn wide(data: &[u8], at: usize) -> DecodeResult<usize> {
    if at + 8 > data.len() { return Err(3); }
    let value = word(data, at) | word(data, at + 4) << 32;
    if value > 9_007_199_254_740_991 { return Err(4); }
    Ok(value)
}

// Entries reference names in the original directory so the platform can decode GB18030.
pub fn directory(data: &[u8], count: usize) -> DecodeResult<Vec<f64>> {
    let mut result = vec![0.0];
    let mut at = 0;
    for _ in 0..count {
        if at + 46 > data.len() || word(data, at) != 0x02014b50 { return Err(10); }
        let flags = short(data, at + 8);
        let name = at + 46;
        let name_len = short(data, at + 28);
        let mut extra = name + name_len;
        let end = extra + short(data, at + 30);
        let next = end + short(data, at + 32);
        if next > data.len() || flags & 1 != 0 || short(data, at + 34) != 0 { return Err(11); }
        let mut fields = [word(data, at + 24), word(data, at + 20), word(data, at + 42)];
        while extra + 4 <= end {
            let limit = extra + 4 + short(data, extra + 2);
            if limit > end { return Err(13); }
            if short(data, extra) == 1 {
                let mut cursor = extra + 4;
                for field in &mut fields {
                    if *field == 0xffffffff {
                        *field = wide(&data[..limit], cursor)?;
                        cursor += 8;
                    }
                }
            }
            extra = limit;
        }
        result.extend([name, name_len, flags, short(data, at + 10), word(data, at + 16),
            fields[0], fields[1], fields[2]].map(|v| v as f64));
        at = next;
    }
    Ok(result)
}

fn be(data: &[u8], at: usize) -> Option<usize> {
    Some(u32::from_be_bytes(data.get(at..at + 4)?.try_into().ok()?) as usize)
}

pub fn mobi_offsets(table: &[u8], size: usize) -> Option<Vec<u32>> {
    let mut offsets = Vec::with_capacity(table.len() / 8 + 1);
    let mut minimum = 78 + table.len();
    for record in table.chunks_exact(8) {
        let offset = be(record, 0)?;
        if offset < minimum || offset >= size { return None; }
        offsets.push(offset as u32);
        minimum = offset + 1;
    }
    offsets.push(size as u32);
    Some(offsets)
}

// Return title and EXTH field spans. Text decoding follows the book's declared encoding.
pub fn mobi_metadata(header: &[u8], length: usize) -> Option<Vec<u32>> {
    let start = 16 + length;
    let title = be(header, 84)?;
    let len = be(header, 88)?;
    if len > 0 && (title < start || title + len > header.len()) { return None; }
    let mut out = vec![title as u32, len as u32, 0];
    if length < 116 || be(header, 128)? & 0x40 == 0 { return Some(out); }
    if header.get(start..start + 4)? != b"EXTH" { return None; }
    let end = start + be(header, start + 4)?;
    let count = be(header, start + 8)?;
    let mut at = start + 12;
    if end > header.len() || end < at || count > (end - at) / 8 { return None; }
    out[2] = 1;
    for _ in 0..count {
        let tag = be(header, at)?;
        let size = be(header, at + 4)?;
        if size < 8 || at + size > end { return None; }
        match tag {
            100 | 503 => out.extend([tag as u32, (at + 8) as u32, (at + size) as u32]),
            121 | 201 | 202 if size == 12 => {
                let value = be(header, at + 8)? as u32;
                if value != u32::MAX { out.extend([tag as u32, value, 0]); }
            }
            _ => {}
        }
        at += size;
    }
    Some(out)
}

pub fn mobi_end(data: &[u8], flags: u32) -> Option<usize> {
    let mut end = data.len();
    for bit in 1..16 {
        if flags & (1 << bit) == 0 { continue; }
        let mut size = 0;
        let mut cursor = end;
        loop {
            let shift = (end - cursor) * 7;
            if shift >= 28 { return None; }
            cursor = cursor.checked_sub(1)?;
            let byte = data[cursor];
            size |= ((byte & 127) as usize) << shift;
            if byte & 128 != 0 { break; }
        }
        if size < end - cursor { return None; }
        end = end.checked_sub(size)?;
    }
    if flags & 1 != 0 {
        let count = (data[end.checked_sub(1)?] & 3) + 1;
        end = end.checked_sub(count as usize)?;
    }
    Some(end)
}

pub fn file_positions(html: &[u16], positions: &[f64], utf8: bool) -> Vec<u32> {
    let mut order: Vec<usize> = (0..positions.len()).collect();
    order.sort_by(|&a, &b| positions[a].total_cmp(&positions[b]));
    let (mut bytes, mut index) = (0usize, 0usize);
    let mut out = Vec::new();
    for id in order {
        while index < html.len() && (bytes as f64) < positions[id] {
            let code = html[index];
            index += 1;
            bytes += match code {
                _ if !utf8 || code < 128 => 1,
                128..=2047 => 2,
                0xd800..=0xdbff if index < html.len() => { index += 1; 4 }
                _ => 3,
            };
        }
        if bytes as f64 == positions[id] && index < html.len() {
            out.extend([id as u32, index as u32]);
        }
    }
    out
}

pub fn flows(table: &[u8], maximum: usize) -> Option<Vec<u32>> {
    if table.get(..4)? != b"FDST" { return None; }
    let start = be(table, 4)?;
    let count = be(table, 8)?;
    if start < 12 || count == 0 || start + count * 8 > table.len() { return None; }
    let mut previous = 0;
    let mut body = 0;
    for i in 0..count {
        let from = be(table, start + 8 * i)?;
        let end = be(table, start + 8 * i + 4)?;
        if from != previous || end < from || (i == 0 && end == 0) { return None; }
        if end > maximum { return Some(vec![0]); }
        if i == 0 { body = end; }
        previous = end;
    }
    Some(vec![body as u32, previous as u32])
}

pub fn record_spans(data: &[u8], lengths: &[u32], flags: u32) -> Option<Vec<u32>> {
    let mut at = 0;
    let mut spans = Vec::new();
    for &length in lengths {
        let next = at + length as usize;
        if length == 0 || length > 1024 * 1024 { return None; }
        let end = mobi_end(data.get(at..next)?, flags)?;
        spans.extend([at as u32, (at + end) as u32]);
        at = next;
    }
    Some(spans)
}

// Part 0: classic end record; 1: ZIP64 locator; 2: ZIP64 end record.
pub fn footer(data: &[u8], part: u32) -> DecodeResult<Vec<f64>> {
    match part {
        0 => {
            let end = (0..data.len().saturating_sub(21)).rev().find(|&i|
                word(data, i) == 0x06054b50 && i + 22 + short(data, i + 20) == data.len()).ok_or(6u32)?;
            if word(data, end + 4) != 0 { return Err(7); }
            let count = short(data, end + 10);
            let length = word(data, end + 12);
            let offset = word(data, end + 16);
            let extended = count == 65535 || length == 0xffffffff || offset == 0xffffffff;
            Ok(vec![0.0, count as f64, length as f64, offset as f64, end as f64, extended as u8 as f64])
        }
        1 => {
            if data.len() < 20 || word(data, 0) != 0x07064b50 || word(data, 4) != 0 ||
                word(data, 16) != 1 { return Err(8); }
            Ok(vec![0.0, wide(data, 8)? as f64])
        }
        _ => {
            if data.len() < 56 || word(data, 0) != 0x06064b50 || word(data, 16) != 0 ||
                word(data, 20) != 0 { return Err(8); }
            Ok(vec![0.0, wide(data, 32)? as f64, wide(data, 40)? as f64, wide(data, 48)? as f64])
        }
    }
}

fn be16(data: &[u8], at: usize) -> Option<usize> {
    Some(u16::from_be_bytes(data.get(at..at + 2)?.try_into().ok()?) as usize)
}

pub fn record_count(data: &[u8], size: usize) -> Option<usize> {
    if data.get(60..68)? != b"BOOKMOBI" || be(data, 72)? != 0 { return None; }
    let count = be16(data, 76)?;
    (count >= 2 && 78 + count * 8 <= size).then_some(count)
}

pub fn header(data: &[u8], count: usize, maximum: usize) -> Option<Vec<u32>> {
    if be16(data, 12)? != 0 { return Some(vec![2]); }
    if data.get(16..20)? != b"MOBI" { return None; }
    let len = be(data, 20)?;
    if len < 76 || len + 16 > data.len() { return None; }
    let version = be(data, 36)?;
    if version > 8 { return Some(vec![3]); }
    if version == 8 && len < 240 { return None; }
    let compression = be16(data, 0)?;
    if !matches!(compression, 1 | 2 | 17480) { return Some(vec![4]); }
    let codepage = be(data, 28)?;
    if !matches!(codepage, 65001 | 1252) { return Some(vec![5]); }
    let records = be16(data, 8)?;
    let size = be16(data, 10)?;
    let text = be(data, 4)?;
    if text > maximum { return Some(vec![6]); }
    if records == 0 || records >= count || size == 0 || text == 0 || text > records * size { return None; }
    let image = if len >= 96 { be(data, 108)? } else { 0 };
    let flags = if version >= 5 && len >= 228 { be16(data, 242)? } else { 0 };
    let flow = if version == 8 { be(data, 192)? } else { 0 };
    let flow_count = if version == 8 { be(data, 196)? } else { 0 };
    let huff = if compression == 17480 { be(data, 112)? } else { 0 };
    let huff_count = if compression == 17480 { be(data, 116)? } else { 0 };
    Some(vec![0, len, version, compression, codepage, records, size, text, image, flags, flow,
        flow_count, huff, huff_count].into_iter().map(|v| v as u32).collect())
}
