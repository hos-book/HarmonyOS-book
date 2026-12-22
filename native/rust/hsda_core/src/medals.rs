// Each row holds a threshold in seconds and two award dates.
// Zero means locked, -1 is a historical award with an unspecified date.
pub fn progress(records: &[f64], local: f64, remote: f64, awarded_at: f64) -> Vec<f64> {
    let mut seconds = local.max(remote);
    for row in records.chunks_exact(3) {
        if row[1] != 0.0 || row[2] != 0.0 {
            seconds = seconds.max(row[0]);
        }
    }
    let mut result = vec![seconds, 1.0, 0.0];
    for (index, row) in records.chunks_exact(3).enumerate() {
        let date = match (row[1], row[2]) {
            (a, b) if a > 0.0 && b > 0.0 => a.min(b),
            (a, b) if a > 0.0 || b > 0.0 => a.max(b),
            (a, b) if a < 0.0 || b < 0.0 => -1.0,
            _ if seconds >= row[0] => {
                result[2] += 1.0;
                awarded_at
            }
            _ => 0.0,
        };
        if date != 0.0 {
            result[1] = (index + 1) as f64;
        }
        result.push(date);
    }
    result
}

// One monotonically increasing contribution per installation.
// The shared legacy bucket represents time recorded before installation counters existed.
pub fn contributions(keys: &[&[u16]], seconds: &[f64]) -> Vec<f64> {
    let mut by_install = std::collections::BTreeMap::new();
    for (index, (&key, &value)) in keys.iter().zip(seconds).enumerate() {
        let entry = by_install.entry(key).or_insert((index, 0.0_f64));
        entry.1 = entry.1.max(value);
    }
    let mut result = vec![0.0];
    for (index, value) in by_install.into_values() {
        result[0] += value;
        result.extend([index as f64, value]);
    }
    result
}
