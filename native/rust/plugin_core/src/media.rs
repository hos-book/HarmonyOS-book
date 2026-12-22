use super::{https, text};
use json::{object, JsonValue};

fn ms(stamp: &str) -> Option<u64> {
    let mut parts = stamp.trim().split(':').rev();
    let s = parts.next()?.replace(',', ".").parse::<f64>().ok()?;
    let minutes = parts.next()?.parse::<f64>().ok()?;
    let hours = parts.next().unwrap_or("0").parse::<f64>().ok()?;
    Some(((hours * 3600.0 + minutes * 60.0 + s) * 1000.0).round() as u64)
}

fn captions(raw: &str) -> JsonValue {
    let mut rows = Vec::new();
    let normalized = raw.replace("\r\n","\n");
    if normalized.contains("-->") {
        for block in normalized.split("\n\n") {
            let mut lines = block.lines();
            let Some((a,b)) = lines.find_map(|line| line.split_once("-->")) else {continue};
            if let (Some(start),Some(end)) = (ms(a),b.split_whitespace().next().and_then(ms)) {
                rows.push((start,end,lines.collect::<Vec<_>>().join("\n")));
            }
        }
    } else {
        for line in normalized.lines() {
            let mut rest = line.trim();
            let mut starts = Vec::new();
            while let Some((tag,tail)) = rest.strip_prefix('[').and_then(|r| r.split_once(']')) {
                if let Some(start) = ms(tag) {starts.push(start);}
                rest = tail;
            }
            for start in starts { rows.push((start,0,rest.trim().to_owned())); }
        }
    }
    rows.sort_by_key(|r|r.0);
    let mut result = JsonValue::new_array();
    for (start,end,line) in rows {
        let _ = result.push(object!{start: start, end: end, text: line});
    }
    result
}

pub fn decorate(entry: &mut JsonValue, node: &JsonValue) -> Option<()> {
    entry["artist"] = text(node,"artist").or_else(||text(node,"detail")).unwrap_or("").into();
    entry["album"] = node["album"].as_str().unwrap_or("").into();
    entry["cues"] = captions(text(node,"lyrics").or_else(||text(node,"subtitles")).unwrap_or(""));
    let mut versions = JsonValue::new_array();
    for line in node["versions"].members() {
        let url = https(&line["url"]);
        if !url.is_empty() {
            versions.push(object!{label: text(line,"label")?,url: url}).ok()?;
        }
    }
    entry["versions"] = versions;
    Some(())
}

pub fn history(input: &JsonValue) -> Option<JsonValue> {
    let episode = &input["episode"];
    let mut result = JsonValue::new_array();
    result.push(episode.clone()).ok()?;
    for previous in input["previous"].members() {
        if previous["id"] != episode["id"] { result.push(previous.clone()).ok()?; }
    }
    Some(result)
}

pub fn playlist(input: &JsonValue) -> Option<JsonValue> {
    let id = text(input,"id")?;
    let selected = text(input,"selected")?;
    let mut chapters = JsonValue::new_array();
    let mut current = None;
    for node in input["tracks"].members().filter(|item|item["type"] == "track") {
        let track = text(node,"id")?;
        let index = chapters.len();
        if track == selected { current = Some(index); }
        chapters.push(object!{
            id: format!("music:{}:{}",id,track), index: index, title: text(node,"text")?, duration: 0,
            source: {type: "url", value: text(node,"target")?},
            music: {cover: node["cover"].clone(), artist: node["artist"].clone(),
                album: node["album"].clone(), cues: node["cues"].clone(), versions: node["versions"].clone()}
        }).ok()?;
    }
    let index = current?;
    let chapter = &chapters[index];
    let book = object!{
        id: format!("music:{}:{}",id,selected), contentType: "audio",
        title: chapter["title"].clone(), author: chapter["music"]["artist"].clone(),
        narrator: "", cover: chapter["music"]["cover"].clone(), category: "music",
        intro: chapter["music"]["album"].clone(), totalDuration: 0, chapterCount: chapters.len(),
        rating: 0, tags: [], bookUrl: "", sourceUrl: "", tocComplete: true, chapters: chapters
    };
    Some(object!{book:book,index:index})
}
