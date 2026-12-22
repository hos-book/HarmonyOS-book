use std::collections::BTreeMap;

fn previous(day: u32) -> u32 {
    if day % 100 > 1 { return day - 1; }
    let mut year = day / 10000;
    let mut month = day / 100 % 100;
    if day < 10101 { return 0; }
    if month == 1 { month = 12; year -= 1; } else { month -= 1; }
    let last = match month {
        2 if year % 4 == 0 && (year % 100 != 0 || year % 400 == 0) => 29,
        2 => 28,
        4 | 6 | 9 | 11 => 30,
        _ => 31,
    };
    year * 10000 + month * 100 + last
}

// Local calendar keys are YYYYMMDD. Rows carry day, seconds and activity kind.
// Output: summary, streak, twelve monthly totals, then sorted daily rows.
pub fn aggregate(rows: &[f64], lifetime: &[f64], today: u32, year: u32) -> Vec<f64> {
    let mut days = BTreeMap::<u32, [f64; 5]>::new();
    let mut result = vec![0.0; 17];
    result[3] = lifetime.iter().sum();
    for row in rows.chunks_exact(3) {
        let key = row[0] as u32;
        let day = days.entry(key).or_default();
        let seconds = row[1].floor().max(0.0);
        day[0] += seconds;
        day[1 + (row[2] as usize).min(3)] += seconds;
    }
    let week = (0..6).fold(today, |day, _| previous(day));
    for (&key, values) in &days {
        if key == today { result[0] = values[0]; }
        if (week..=today).contains(&key) { result[1] += values[0]; }
        if key <= today && key / 100 == today / 100 { result[2] += values[0]; }
        let month = key / 100 % 100;
        if key / 10000 == year && (1..=12).contains(&month) { result[4 + month as usize] += values[0]; }
        result.push(key as f64);
        result.extend(values);
    }
    let mut date = today;
    for index in 0..=days.len() {
        if days.get(&date).is_some_and(|v| v[0] > 0.0) { result[4] += 1.0; }
        else if index > 0 { break; }
        date = previous(date);
    }
    result
}
