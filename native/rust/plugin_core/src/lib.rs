use json::{object, JsonValue};
mod discussion;
mod media;
mod qingye;

const CAPABILITIES: [&str; 9] = [
    "bookshelf", "hotComment",
    "ranking", "rankingStyle", "paragraphComment", "chapterComment", "bookSource", "music", "video",
];

fn text<'a>(value: &'a JsonValue, key: &str) -> Option<&'a str> {
    value[key].as_str().filter(|s| !s.trim().is_empty())
}

fn account(value: &JsonValue, host: &str) -> Option<JsonValue> {
    let login = https(&value["loginUrl"]);
    let cookie = https(&value["cookieUrl"]);
    let domain = cookie.strip_prefix("https://")?.split(['/', '?', '#']).next()?;
    if host.is_empty() || !domain.eq_ignore_ascii_case(host) || login.len() <= 8 { return None; }
    let mut names = JsonValue::new_array();
    if !value["cookieNames"].is_null() && !value["cookieNames"].is_array() { return None; }
    for field in value["cookieNames"].members() {
        let name = field.as_str()?.trim();
        if name.is_empty() { return None; }
        names.push(name).ok()?;
    }
    Some(object!{loginUrl: login, cookieUrl: cookie, cookieNames: names})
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
    let ranking_style = if capabilities.members().any(|key| key == "rankingStyle") {
        let style = &value["rankingStyle"];
        let mut sections = JsonValue::new_array();
        for section in style["sections"].members() {
            let section_type = section["type"].as_str()?;
            if sections.members().any(|s| s["type"] == section_type) { continue; }
            match section_type {
                "platformTabs" | "boardTabs" | "boardHeader" | "top" | "books" |
                "more" | "footerActions" | "state" => {}
                _ => return None,
            }
            let mut actions = JsonValue::new_array();
            for action in section["actions"].members() {
                if actions.members().any(|item| item == action) { continue; }
                match action.as_str()? {
                    "refresh" | "sort" | "backTop" => actions.push(action.clone()).ok()?,
                    _ => return None,
                }
            }
            sections.push(object!{
                type: section_type,
                style: section["style"].as_str().unwrap_or("default"),
                layout: section["layout"].as_str().unwrap_or("grid"),
                count: section["count"].as_u32().unwrap_or(3).clamp(1, 5),
                columns: section["columns"].as_u32().unwrap_or(2).clamp(1, 6),
                card: section["card"].as_str().unwrap_or("poster"),
                showUpdatedAt: section["showUpdatedAt"].as_bool().unwrap_or(false),
                showCount: section["showCount"].as_bool().unwrap_or(false),
                actions: actions
            }).ok()?;
        }
        if sections.len() == 0 { return None; }
        let card = &style["card"];
        object!{
            background: ranking_color(&style["background"]),
            sections: sections,
            card: object!{
                cover: card["cover"].as_str().unwrap_or("coverUrl"),
                title: card["title"].as_str().unwrap_or("title"),
                author: card["author"].as_str().unwrap_or("author"),
                rank: card["rank"].as_str().unwrap_or("rank"),
                rating: card["rating"].as_str().unwrap_or("rating"),
                radius: card["radius"].as_u32().unwrap_or(12).clamp(0, 32),
                surface: ranking_color(&card["surface"])
            }
        }
    } else { JsonValue::Null };
    let script = text(value,"script").unwrap_or("");
    if script.is_empty() && shelf.is_null() && !value["ranking"].is_object() &&
        ranking_style.is_null() &&
        !value["annotations"].is_array() { return None; }
    let mut pack = object!{
        id: id, name: text(value,"name")?, version: text(value,"version")?,
        commentHosts: comment_hosts,
        capabilities: capabilities, script: script, active: false, bookshelf: shelf,
        ranking: value["ranking"].clone(), rankingStyle: ranking_style,
        annotations: value["annotations"].clone(),
        host: host, storage: value["storage"].as_bool().unwrap_or(false), data: "", accountCookie: ""
    };
    if !value["account"].is_null() { pack["account"] = account(&value["account"], host)?; }
    Some(pack)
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

fn ranking_color(value: &JsonValue) -> &str {
    value.as_str().filter(|s| {
        (matches!(s.len(),7|9) && s.starts_with('#') && s[1..].bytes().all(|c| c.is_ascii_hexdigit())) ||
        matches!(*s, "@theme.background" | "@theme.surface" | "@theme.textPrimary" |
            "@theme.textSecondary" | "@theme.textTertiary" | "@theme.brand" |
            "@theme.brandSoft" | "@theme.divider" | "@theme.shadow")
    }).unwrap_or("")
}

pub fn transform(input: &[u16], operation: u32) -> Option<Vec<u16>> {
    let value = json::parse(&String::from_utf16(input).ok()?).ok()?;
    let result = match operation {
        7 if value["format"] == "qyplugin" => qingye::manifest(&value)?,
        7 => manifest(&value)?,
        8 => page(&value)?,
        9 => media::history(&value)?,
        11 => discussion::groups(&value)?,
        12 => media::playlist(&value)?,
        13 => discussion::append(&value)?,
        14 => discussion::account(&value)?,
        15 => qingye::source_result(&value)?,
        16 => qingye::registry(&value)?,
        17 => qingye::compatible(&value)?,
        18 => qingye::summary(&value)?,
        _ => return None,
    };
    Some(result.dump().encode_utf16().collect())
}
