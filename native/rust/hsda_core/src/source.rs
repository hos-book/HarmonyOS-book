use hsda_text_core::js_space;

// The host supplies numeric scope bindings only. Other syntax stays in NativeExpr.
pub fn arithmetic(rule: &[u16], names: &[&[u16]], values: &[f64]) -> Option<f64> {
    let mut pos = 0;
    let mut sum = 0.0;
    let mut term = 0.0;
    let mut op = b'+';
    let mut steps = 0;
    loop {
        while pos < rule.len() && js_space(rule[pos]) { pos += 1; }
        let start = pos;
        let first = u8::try_from(*rule.get(pos)?).ok()?;
        let value = if first.is_ascii_digit() {
            while pos < rule.len() && matches!(rule[pos], 48..=57 | 46) { pos += 1; }
            String::from_utf16(&rule[start..pos]).ok()?.parse::<f64>().ok()?
        } else if first.is_ascii_alphabetic() || first == b'_' {
            while pos < rule.len() && matches!(rule[pos], 65..=90 | 97..=122 | 48..=57 | 95) { pos += 1; }
            let key = &rule[start..pos];
            let id = names.iter().position(|&name| name == key)?;
            *values.get(id)?
        } else { return None; };
        steps += if start == 0 { 1 } else { 2 };
        if steps > 3_000_000 { return None; }
        match op {
            b'+' => { sum += term; term = value; }
            b'-' => { sum += term; term = -value; }
            b'*' => term *= value,
            b'/' => term = if value == 0.0 { 0.0 } else { term / value },
            b'%' => term = if value == 0.0 { 0.0 } else { term % value },
            _ => return None,
        }
        while pos < rule.len() && js_space(rule[pos]) { pos += 1; }
        if pos == rule.len() { return Some(sum + term); }
        op = u8::try_from(rule[pos]).ok()?;
        pos += 1;
    }
}

pub fn toc_mode(title: &[u16], url: &[u16]) -> u32 {
    let title = String::from_utf16_lossy(title);
    let url = String::from_utf16_lossy(url);
    match (title.as_str(), url.as_str()) {
        ("text" | "@text", "href" | "@href") => 1,
        ("a@text" | "tag.a@text" | "tag.a.0@text", "a@href" | "tag.a@href" | "tag.a.0@href") => 2,
        _ => 0,
    }
}
