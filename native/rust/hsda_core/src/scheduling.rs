use std::collections::BTreeSet;

// Stable priority buckets keep original source order within each chapter tier.
pub fn unique(keys: &[&[u16]], tiers: &[u8]) -> Vec<u32> {
    let mut seen = BTreeSet::new();
    let mut result = Vec::new();
    for tier in 0..=tiers.iter().copied().max().unwrap_or(0) {
        for (i, &key) in keys.iter().enumerate() {
            if tiers.get(i).copied().unwrap_or(0) == tier && !key.is_empty() && seen.insert(key) {
                result.push(i as u32);
            }
        }
    }
    result
}

pub fn eviction_order(times: &[f64]) -> Vec<u32> {
    let mut order: Vec<u32> = (0..times.len() as u32).collect();
    order.sort_by(|&a, &b| times[a as usize].total_cmp(&times[b as usize]));
    order
}

pub fn prefetch(durations: &[f64], target: f64, concurrency: usize) -> usize {
    let (mut ready, mut pending) = (0.0, 0);
    for (i, &duration) in durations.iter().enumerate() {
        if ready >= target { return i; }
        if duration > 0.0 { ready += duration; }
        else if pending == concurrency { return i; }
        else { pending += 1; }
    }
    durations.len()
}

pub fn download_status(states: &[u8], paused: bool) -> u32 {
    let mut status = 0;
    for state in states {
        match state {
            1 => return if paused { 1 } else { 2 },
            2 => status = 3,
            3 if status == 0 => status = 4,
            _ => {}
        }
    }
    status
}

pub fn download_payload(bytes: &[u8]) -> u32 {
    let audio: &[&[u8]] = &[b"ID3", b"fLaC", b"OggS", b"MAC ", b"#!AMR\n", b"#!AMR-WB\n",
        &[0x30,0x26,0xb2,0x75,0x8e,0x66,0xcf,0x11,0xa6,0xd9,0,0xaa,0,0x62,0xce,0x6c]];
    if audio.iter().any(|s| bytes.starts_with(s)) ||
        bytes.starts_with(b"RIFF") && bytes.get(8..12) == Some(b"WAVE") ||
        bytes.starts_with(b"FORM") && (bytes.get(8..12) == Some(b"AIFF") || bytes.get(8..12) == Some(b"AIFC")) ||
        bytes.get(4..8) == Some(b"ftyp") ||
        bytes.first() == Some(&255) && bytes.get(1).is_some_and(|b| b & 224 == 224) { return 1; }
    let data = bytes.strip_prefix(&[239, 187, 191]).unwrap_or(bytes);
    if !data.iter().all(|&b| matches!(b, 9 | 10 | 13 | 32..=126)) { return 0; }
    let text = data.trim_ascii();
    if text.is_empty() || text.len() >= 8 || matches!(text[0], 60 | 123 | 91) ||
        text.get(..5).is_some_and(|s| s.eq_ignore_ascii_case(b"error")) { return 2; }
    0
}
