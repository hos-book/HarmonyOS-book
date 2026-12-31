use super::{object, https, text, JsonValue};

fn string(value: &JsonValue, keys: &[&str]) -> String {
    for key in keys {
        let field = &value[*key];
        if field.is_number() || text(value, key).is_some() { return field.to_string(); }
    }
    String::new()
}

fn variables(item: &JsonValue, book_url: &str) -> JsonValue {
    let mut vars = JsonValue::new_object();
    vars["qyBookUrl"] = book_url.into();
    if !item["variable"].is_null() { vars["qyVariable"] = item["variable"].dump().into(); }
    vars
}

pub fn source_result(input: &JsonValue) -> Option<JsonValue> {
    let source = &input["source"];
    let req = &input["request"];
    let value = &input["result"];
    let action = input["action"].as_str()?;
    let book_url = req["bookUrl"].as_str().unwrap_or_default();
    let mut out = JsonValue::new_array();
    match action {
        "exploreMenus" => {
            let menus = if value.is_array() { value } else if value["menus"].is_array() { &value["menus"] } else { &value["items"] };
            for item in menus.members() {
                let title = string(item, &["title", "name", "label"]);
                let url = string(item, &["url", "address", "value"]);
                if title.is_empty() || (url.is_empty() && item["type"] != "group") { continue; }
                out.push(object!{id: text(item,"id").unwrap_or(&url), title: title,
                    type: if url.is_empty() { "group" } else { "link" },
                    group: string(item, &["group"]), url: url}).ok()?;
            }
        }
        "readerAction" => return Some(object! {
            commentData: string(value, &["commentData"]), offline: value["offline"] == true,
            url: https(&value["url"]), html: string(value, &["html"]), value: string(value, &["value"]),
            message: string(value, &["message"])
        }),
        "search" | "explore" | "detail" => {
            let detail = action == "detail";
            let items = if value.is_array() { value } else { &value["items"] };
            let book = if value["book"].is_object() { &value["book"] } else { value };
            for item in items.members().filter(|_| !detail).chain(std::iter::once(book).filter(|_| detail)) {
                let address = text(item, "bookUrl").or_else(|| text(item, "url")).unwrap_or(book_url);
                let title = string(item, &["name", "title", "bookName"]);
                if !detail && (title.is_empty() || address.is_empty()) { continue; }
                let mut result = object! {
                    name: title, author: string(item, &["author", "authorName"]),
                    coverUrl: string(item, &["coverUrl", "cover"]), intro: string(item, &["intro", "description"]),
                    kind: string(item, &["kind", "category"]), lastChapter: string(item, &["lastChapter", "latestChapter"]),
                    updateTime: string(item, &["updateTime"]), wordCount: string(item, &["wordCount"]),
                    bookUrl: address, tocUrl: text(item, "tocUrl").unwrap_or(address),
                    sourceName: source["name"].clone(), sourceUrl: source["id"].clone(),
                    contentType: source["mediaType"].clone(), variables: variables(item, address)
                };
                if let Some(done) = item["completed"].as_bool() { result["completed"] = done.into(); }
                if detail { return Some(result); }
                if out.len() >= 50 { break; }
                out.push(result).ok()?;
            }
        }
        "toc" => {
            let chapters = if value.is_array() { value } else { &value["chapters"] };
            for item in chapters.members().take(20000) {
                let url = string(item, &["url", "chapterUrl"]);
                if url.is_empty() { continue; }
                out.push(object! {
                    name: string(item, &["title", "name", "chapterTitle"]), url: url,
                    duration: item["durationMs"].as_u64().unwrap_or_default(),
                    isVip: item["isVip"] == true, isVolume: item["isVolume"] == true,
                    variables: variables(item, book_url)
                }).ok()?;
            }
        }
        "content" => {
            let body = value.as_str().map(str::to_owned).unwrap_or_else(|| string(value, &["text", "content", "html"]));
            let mut images = JsonValue::new_array();
            for image in value["images"].members() {
                if let Some(url) = image.as_str().or_else(|| text(image, "url")) { images.push(url).ok()?; }
            }
            let headers = if value["headers"].is_object() { value["headers"].clone() } else { JsonValue::new_object() };
            return Some(object! {
                title: string(value, &["title", "chapterTitle"]), content: body.clone(), richContent: body,
                audioUrl: string(value, &["audioUrl"]), videoUrl: string(value, &["videoUrl"]),
                mediaType: source["mediaType"].clone(), imageUrls: images, imageSizes: JsonValue::new_array(),
                requestHeaders: headers, nextContentUrl: "", variables: JsonValue::new_object(),
                interactions: JsonValue::new_array(), hasInteractions: false
            });
        }
        _ => return None,
    }
    Some(out)
}

fn version(raw: &str) -> Option<Vec<u32>> {
    let mut fields = raw.split('.').map(|part| part.parse::<u32>().ok()).collect::<Option<Vec<_>>>()?;
    while fields.last() == Some(&0) { fields.pop(); }
    Some(fields)
}

pub fn compatible(value: &JsonValue) -> Option<JsonValue> {
    let host = version(text(value, "host")?)?;
    for (key, minimum) in [("minHostVersion", true), ("maxHostVersion", false)] {
        if let Some(limit) = text(value, key) {
            let limit = version(limit)?;
            if (minimum && host < limit) || (!minimum && host > limit) { return Some(false.into()); }
        }
    }
    Some(true.into())
}

pub fn summary(input: &JsonValue) -> Option<JsonValue> {
    let sources = &input["sources"];
    let mut groups = std::collections::HashSet::new();
    let (mut enabled, mut native, mut plugins) = (0usize, 0usize, 0usize);
    for source in sources.members() {
        if source["enabled"] == true { enabled += 1; }
        match source["engine"].as_str() {
            Some("light-native") => native += 1,
            Some("qyplugin") => plugins += 1,
            _ => (),
        }
        if let Some(group) = text(source, "bookSourceGroup") {
            groups.extend(group.split([',', '，', ';', '；']).map(str::trim).filter(|g| !g.is_empty()));
        }
    }
    let online = input["origins"].members().filter_map(|v| v.as_str())
        .filter(|s| s.starts_with("https://") || s.starts_with("http://") || s.starts_with("qyplugin://")).count();
    Some(object!{totalSources: sources.len(), enabledSources: enabled, onlineBooks: online,
        nativeSources: native, compatSources: sources.len() - native - plugins,
        pluginSources: plugins, groupCount: groups.len()})
}

// 仅为宿主已接通的能力建立索引。相同优先级保持安装顺序。
pub fn registry(items: &JsonValue) -> Option<JsonValue> {
    let mut active: Vec<_> = items.members().filter(|v| v["active"] == true).collect();
    let mut result = JsonValue::new_object();
    for pack in &active {
        for key in pack["capabilities"].members() {
            let key = key.as_str()?;
            if pack["qingye"] == true {
                match key {
                    "sourceManager" if pack["manageSources"] == true => (),
                    "tools" | "homeTabs" | "readerActions" | "interaction" | "contentSources" | "contentSource" => (),
                    "readerEvents" if pack["reader"] == true => (),
                    _ => continue,
                }
            } else if !super::CAPABILITIES.contains(&key) { continue; }
            if result[key].is_null() { result[key] = JsonValue::new_array(); }
            result[key].push(pack["id"].clone()).ok()?;
        }
    }
    active.sort_by_key(|pack| pack["order"].as_i32().unwrap_or_default());
    let mut processors = JsonValue::new_array();
    for pack in active {
        if pack["reader"] == true && pack["capabilities"].members().any(|c| c == "contentProcessor") {
            processors.push(pack["id"].clone()).ok()?;
        }
    }
    result["contentProcessor"] = processors;
    Some(result)
}

pub fn manifest(value: &JsonValue) -> Option<JsonValue> {
    let id = text(value, "id")?;
    if !id.bytes().all(|c| c.is_ascii_alphanumeric() || b"._-".contains(&c)) {
        return None;
    }
    let name = text(value, "name")?;
    let contributes = &value["contributes"];
    let primary = text(contributes, "primaryAction").unwrap_or("");
    let mut panels = Vec::new();
    let mut reader_actions = JsonValue::new_array();
    let mut capabilities = JsonValue::new_array();
    for (key, contribution) in contributes.entries() {
        if !matches!(key, "sourceManager" | "readerActions" | "readerEvents" | "contentProcessor" | "interaction" |
            "contentSources" | "contentSource" | "tools" | "homeTabs") { continue; }
        capabilities.push(key).ok()?;
        if key == "readerActions" {
            for item in contribution.members() {
                let path = text(item, "panel").unwrap_or("");
                if path.is_empty() && text(item, "handler").is_none() { continue; }
                reader_actions.push(object! {
                    action: text(item, "id").unwrap_or(path), path: path,
                    title: text(item, "title").unwrap_or(name),
                    handler: text(item, "handler").unwrap_or(""), bookTypes: item["bookTypes"].clone()
                }).ok()?;
            }
        }
        let kind = match key {
            "tools" => "tool",
            "homeTabs" => "homeTab",
            _ => continue,
        };
        for item in contribution.members() {
            let Some(path) = text(item, "panel") else { continue };
            let action = format!("{}:{}", kind, text(item, "id").unwrap_or(""));
            panels.push(object! {
                action: action, path: path, title: text(item, "title").unwrap_or(name),
                handler: text(item, "handler").unwrap_or("")
            });
        }
    }
    let manager = &contributes["sourceManager"];
    if let Some(path) = text(manager, "panel") {
        if !panels.iter().any(|panel| panel["path"] == path) {
            panels.push(object!{action: "sourceManager", path: path,
                title: text(manager, "title").unwrap_or(name), handler: text(manager, "handler").unwrap_or("")});
        }
    }
    panels.sort_by_key(|p| p["action"] != primary);
    let mut entries = JsonValue::new_array();
    for panel in panels {
        if !entries.members().any(|p| p["path"] == panel["path"] && p["handler"] == panel["handler"]) {
            entries.push(panel).ok()?;
        }
    }
    let mut config = JsonValue::new_object();
    for setting in value["settings"].members() {
        if let Some(key) = text(setting, "key") { config[key] = setting["default"].clone(); }
    }
    let mut sources = JsonValue::new_array();
    for source in contributes["contentSources"].members()
        .chain(std::iter::once(&contributes["contentSource"])) {
        let Some(title) = text(source, "name") else { continue };
        let key = text(source, "id").unwrap_or("default");
        let media = text(source, "mediaType").unwrap_or("text");
        if !matches!(media, "text" | "audio" | "comic") || !source["handlers"].is_object() ||
            sources.members().any(|s| s["sourceId"] == key) { return None; }
        sources.push(object! {
            pluginId: id, sourceId: key, name: title, mediaType: media,
            id: format!("qyplugin://{id}/{key}"), group: source["group"].clone(),
            sourceType: match media { "audio" => 1, "comic" => 2, _ => 0 },
            hasExplore: source["hasExplore"] == true, handlers: source["handlers"].clone()
        }).ok()?;
    }
    let mut qy = object! {
        panels: entries, main: text(value, "main").unwrap_or(""), config: config,
        readerActions: reader_actions, sources: sources,
        order: contributes["contentProcessor"]["order"].as_i32().unwrap_or_default()
    };
    if let Some(handler) = text(manager, "preprocessImportHandler") { qy["importHandler"] = handler.into(); }
    let interaction = &contributes["interaction"];
    if let Some(path) = text(interaction, "panel") {
        qy["interaction"] = object! {
            action: text(interaction, "id").unwrap_or(path), path: path,
            title: text(interaction, "title").unwrap_or(name),
            handler: text(interaction, "panelHandler").unwrap_or("loadInteractionPanel")
        };
    }
    let processor = &contributes["contentProcessor"];
    qy["contentHandler"] = text(processor, "handler").unwrap_or("contentProcessor").into();
    let reader_events = &contributes["readerEvents"];
    qy["readerEventHandler"] = text(reader_events, "handler").unwrap_or("onReaderEvent").into();
    qy["readerEvents"] = reader_events["events"].clone();
    for key in ["domains", "permissions"] {
        qy[key] = if value[key].is_array() { value[key].clone() } else { JsonValue::new_array() };
    }
    for key in ["format", "abi", "minHostVersion", "maxHostVersion"] {
        if let Some(raw) = value[key].as_str() {
            qy[key] = raw.into();
        }
    }
    if capabilities.is_empty() { return None; }
    Some(object! {
        id: id, name: name, version: text(value, "version")?, active: false,
        capabilities: capabilities, qy: qy, script: "", data: "{}", accountCookie: ""
    })
}
