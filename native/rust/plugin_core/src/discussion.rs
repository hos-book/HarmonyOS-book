use super::{https, text};
use json::{object, JsonValue};
use std::collections::BTreeMap;

fn compact(text: &str) -> String {
    text.chars().filter(|c| !c.is_whitespace()).collect()
}

fn message(plugin: &str, node: &JsonValue, body: &str) -> JsonValue {
    let mut item = object!{
        id: format!("{}:{}", plugin, node["id"]), plugin: plugin,
        author: text(node,"author").or_else(||text(node,"detail")).unwrap_or(""),
        avatar: https(&node["avatar"]), text: body,
        time: node["time"].as_str().unwrap_or(""),
        likes: node["likes"].as_str().unwrap_or(""),
        replyTo: node["replyTo"].as_str().unwrap_or("")
    };
    if let Some(cursor) = text(node, "thread") {
        item["thread"] = cursor.into();
    }
    item
}

fn cursor(list: &mut JsonValue, plugin: &str, token: &JsonValue) {
    if let Some(token) = token.as_str().filter(|s| !s.is_empty()) {
        let next = object!{plugin: plugin, token: token};
        if !list.members().any(|v| v == &next) { let _ = list.push(next); }
    }
}

pub fn append(value: &JsonValue) -> Option<JsonValue> {
    let plugin = text(value, "plugin")?;
    let mut page = value["page"].clone();
    let mut ids: std::collections::HashSet<String> = page["items"].members()
        .map(|m| m["id"].to_string()).collect();
    page["cursors"].array_remove(0);
    for row in value["result"]["items"].members() {
        let Some(body) = text(row, "text") else { continue };
        let item = message(plugin, row, body);
        if ids.insert(item["id"].to_string()) { page["items"].push(item).ok()?; }
    }
    for next in value["result"]["next"].members() {
        cursor(&mut page["cursors"], plugin, next);
    }
    Some(page)
}

pub fn account(value: &JsonValue) -> Option<JsonValue> {
    let data = if value["data"].is_object() { &value["data"] } else { value };
    let mut result = object!{uid: data["uid"].clone(), status: data["logicCode"].clone()};
    let vid = ["webLoginVid", "web_login_vid", "vid"].iter()
        .map(|key| &data[*key]).find(|v| v.is_string() || v.is_number());
    if let (Some(id), Some(token)) = (vid, text(data,"accessToken").or_else(|| text(data,"access_token"))) {
        result["cookie"] = format!("wr_vid={id}; wr_skey={token}").into();
    }
    Some(result)
}

pub fn groups(value: &JsonValue) -> Option<JsonValue> {
    let content = value["content"].as_str()?;
    let mut offset = 0;
    let mut paragraphs = Vec::new();
    for line in content.split_inclusive(['\n', '\u{2029}']) {
        let end = offset + line.trim_end().encode_utf16().count();
        offset += line.encode_utf16().count();
        if !line.trim().is_empty() { paragraphs.push((compact(line), end)); }
    }
    let mut actions = BTreeMap::new();
    let mut tail = JsonValue::Null;
    for action in value["source"].members() {
        if action["chapterCount"].is_string() {
            tail = action.clone();
        } else {
            actions.insert(action["offset"].as_usize()?, action.clone());
        }
    }
    let mut grouped: BTreeMap<usize, JsonValue> = BTreeMap::new();
    let mut chapter = JsonValue::new_array();
    let mut hot = Vec::new();
    let mut chapter_pages = JsonValue::new_array();
    let mut pages = BTreeMap::new();
    for batch in value["batches"].members() {
        let local = batch["annotations"].members().filter(|group| {
            group["book"] == value["book"] &&
            (group["author"].is_null() || group["author"] == value["author"]) &&
            (if group["chapterIndex"].is_null() { group["chapter"] == value["chapter"] }
                else { group["chapterIndex"] == value["chapterIndex"] })
        }).flat_map(|group| group["items"].members());
        for node in batch["items"].members().chain(local) {
            if !node["capability"].is_null() && node["capability"] != batch["capability"] { continue; }
            if node["type"] != "comment" { continue; }
            let Some(body) = text(node, "text") else { continue };
            let plugin = batch["id"].as_str()?;
            let mut item = message(plugin, node, body);
            if batch["capability"] == "hotComment" {
                item["scope"] = "hot".into();
                item["hot"] = true.into();
                hot.push(item);
                continue;
            }
            if batch["capability"] == "chapterComment" ||
                (batch["capability"] == "combined" && node["scope"] == "chapter") {
                item["scope"] = "chapter".into();
                cursor(&mut chapter_pages, plugin, &node["next"]);
                cursor(&mut chapter_pages, plugin, &node["remaining"]);
                chapter.push(item).ok()?;
                continue;
            }
            let position = node["paragraph"].as_usize().and_then(|i| paragraphs.get(i));
            let found = if let Some(anchor) = text(node,"anchor") {
                let key = compact(anchor);
                position.filter(|p| p.0 == key).or_else(|| paragraphs.iter().find(|p| p.0 == key))
            } else { position };
            if let Some((_,end)) = found {
                item["scope"] = "paragraph".into();
                cursor(pages.entry(*end).or_insert_with(JsonValue::new_array), plugin, &node["next"]);
                grouped.entry(*end).or_insert_with(JsonValue::new_array).push(item).ok()?;
            }
        }
    }
    for (end, items) in grouped {
        let action = actions.entry(end).or_insert_with(|| object!{
            offset: end, label: format!("comments {}",items.len()), title: "paragraph",
            url: ""
        });
        action["messages"] = object!{items: items, empty: false, cursors: pages.remove(&end)?};
    }
    if !hot.is_empty() {
        hot.sort_by_key(|item| std::cmp::Reverse(item["likes"].as_str()
            .and_then(|s| s.parse::<u64>().ok()).unwrap_or(0)));
        let mut featured = JsonValue::new_array();
        for item in hot.iter().take(2) {
            featured.push(object!{user: item["author"].clone(), text: item["text"].clone(),
                likes: item["likes"].clone()}).ok()?;
        }
        for row in tail["hots"].members() { featured.push(row.clone()).ok()?; }
        let mut merged = JsonValue::new_array();
        for item in hot.iter().chain(chapter.members()) {
            if !merged.members().any(|old| old["id"] == item["id"]) {
                merged.push(item.clone()).ok()?;
            }
        }
        chapter = merged;
        if tail.is_null() {
            tail = object!{offset: offset, label: "", title: "", url: "", chapterCount: chapter.len().to_string()};
        }
        tail["hots"] = featured;
        tail["preview"] = chapter[0]["text"].clone();
    }
    if chapter.len() > 0 {
        if tail.is_null() {
            tail = object!{
                offset: offset, label: "", title: "", url: "",
                chapterCount: chapter.len().to_string(), preview: chapter[0]["text"].clone()
            };
        }
        tail["messages"] = object!{items: chapter, empty: false, cursors: chapter_pages};
    }
    let comments: Vec<JsonValue> = actions.into_values().collect();
    Some(object!{paragraphs: comments, chapter: tail})
}
