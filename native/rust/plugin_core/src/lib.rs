use json::{object, JsonValue};
mod discussion;
mod media;

const CAPABILITIES: [&str; 8] = [
    "bookshelf", "hotComment",
    "ranking", "paragraphComment", "chapterComment", "bookSource", "music", "video",
];

fn text<'a>(value: &'a JsonValue, key: &str) -> Option<&'a str> {
    value[key].as_str().filter(|s| !s.trim().is_empty())
}

fn manifest(value: &JsonValue) -> Option<JsonValue> {
    let id = text(value, "id")?;
    if value["format"].as_u32()? != 3 || !id.contains('.') ||
        !id.bytes().all(|c| c.is_ascii_alphanumeric() || b"._-".contains(&c)) {
        return None;
    }
    let mut capabilities = JsonValue::new_array();
    for item in value["capabilities"].members() {
        let name = item.as_str()?;
        if !CAPABILITIES.contains(&name) || capabilities.members().any(|x| x == item) {
            return None;
        }
        capabilities.push(name).ok()?;
    }
    if capabilities.len() == 0 { return None; }
    let host = value["host"].as_str().unwrap_or("");
    if !host.bytes().all(|c| c.is_ascii_alphanumeric() || b".-".contains(&c)) {
        return None;
    }
    let mut comment_hosts = JsonValue::new_array();
    for domain in value["commentHosts"].members() {
        let name = domain.as_str()?;
        if !name.contains('.') || !name.bytes().all(|c| c.is_ascii_alphanumeric() || b".-".contains(&c)) {
            return None;
        }
        comment_hosts.push(name).ok()?;
    }
    let shelf = if capabilities.members().any(|key| key == "bookshelf") {
        let style = &value["bookshelf"];
        let mut sections = JsonValue::new_array();
        for section in style["sections"].members() {
            match section.as_str()? {
                "recent" | "folders" | "books" | "groups" | "decoration" => sections.push(section.clone()).ok()?,
                _ => return None,
            }
        }
        if sections.len() == 0 { return None; }
        object!{
            sections: sections, layout: style["layout"].as_str().unwrap_or("grid"),
            columns: style["columns"].as_u32().unwrap_or(3).clamp(1, 6),
            gap: style["gap"].as_u32().unwrap_or(12),
            ratio: style["ratio"].as_f64().filter(|v| *v > 0.0).unwrap_or(0.72),
            width: style["width"].as_u32().unwrap_or(104),
            radius: style["radius"].as_u32().unwrap_or(6),
            shadow: style["shadow"].as_u32().unwrap_or(4),
            border: color(&style["border"]), plank: color(&style["plank"]),
            background: color(&style["background"]), gradient: color(&style["gradient"]),
            image: https(&style["image"]), decoration: https(&style["decoration"]),
            color: color(&style["color"]), accent: color(&style["accent"]),
            fields: if style["fields"].is_array() { style["fields"].clone() }
                else { json::array!["title", "author"] },
            progress: style["progress"].as_str().unwrap_or("bar"),
            recentTitle: style["recentTitle"].as_str().unwrap_or(""),
            pressScale: style["pressScale"].as_f64().unwrap_or(0.96),
            spring: style["spring"].as_bool().unwrap_or(true)
        }
    } else { JsonValue::Null };
    let script = text(value,"script").unwrap_or("");
    if script.is_empty() && shelf.is_null() && !value["ranking"].is_object() &&
        !value["annotations"].is_array() { return None; }
    Some(object!{
        id: id, name: text(value,"name")?, version: text(value,"version")?,
        commentHosts: comment_hosts,
        capabilities: capabilities, script: script, active: false, bookshelf: shelf,
        ranking: value["ranking"].clone(), annotations: value["annotations"].clone(),
        host: host, storage: value["storage"].as_bool().unwrap_or(false), data: ""
    })
}

fn page(value: &JsonValue) -> Option<JsonValue> {
    let capability = text(value,"capability")?;
    let page = &value["children"];
    let nodes = if page.is_array() { page } else { &page["children"] };
    if !CAPABILITIES.contains(&capability) || !nodes.is_array() { return None; }
    let mut result = JsonValue::new_array();
    let mut ids = std::collections::HashSet::new();
    for node in nodes.members() {
        let id = text(node,"id")?;
        if !ids.insert(id) { return None; }
        let kind = text(node,"type")?;
        let target = match (capability, kind) {
            (_, "title" | "text") => "",
            (_, "button") => text(node,"target")?,
            ("bookSource", "sources") => "ruleSources",
            ("bookSource", "importSource") => "importSource",
            ("ranking" | "bookSource", "book") => text(node,"target")?,
            ("paragraphComment" | "chapterComment" | "hotComment", "comment") => "",
            ("music","track") | ("video","episode") => {
                let url = text(node,"target")?;
                if !url.starts_with("https://") { return None; }
                url
            }
            _ => return None,
        };
        let mut entry = object!{
            id: id, type: kind, text: text(node,"text")?, target: target,
            bookId: node["bookId"].as_str().unwrap_or(""),
            detail: node["detail"].as_str().unwrap_or(""),
            cover: https(&node["cover"]), badge: node["badge"].as_str().unwrap_or(""),
            background: color(&node["background"]), color: color(&node["color"]),
            fontSize: node["fontSize"].as_u32().unwrap_or(if kind == "title" {20} else {16}),
            radius: node["radius"].as_u32().unwrap_or(12),
            coverWidth: node["coverWidth"].as_u32().unwrap_or(64),
            ratio: node["ratio"].as_f64().filter(|r| *r > 0.0).unwrap_or(0.72)
        };
        if matches!(kind, "track" | "episode") { media::decorate(&mut entry, node)?; }
        result.push(entry).ok()?;
    }
    Some(object!{
        children: result, columns: page["columns"].as_u32().unwrap_or(1).clamp(1, 6),
        gap: page["gap"].as_u32().unwrap_or(10), title: page["title"].as_str().unwrap_or(""),
        background: color(&page["background"])
    })
}

fn https(value: &JsonValue) -> &str {
    value.as_str().filter(|s| s.starts_with("https://")).unwrap_or("")
}

fn color(value: &JsonValue) -> &str {
    value.as_str().filter(|s| matches!(s.len(),7|9) && s.starts_with('#')
        && s[1..].bytes().all(|c| c.is_ascii_hexdigit())).unwrap_or("")
}

pub fn transform(input: &[u16], operation: u32) -> Option<Vec<u16>> {
    let value = json::parse(&String::from_utf16(input).ok()?).ok()?;
    let result = match operation {
        7 => manifest(&value)?,
        8 => page(&value)?,
        9 => media::history(&value)?,
        11 => discussion::groups(&value)?,
        12 => media::playlist(&value)?,
        13 => discussion::append(&value)?,
        14 => discussion::account(&value)?,
        _ => return None,
    };
    Some(result.dump().encode_utf16().collect())
}
