use json::{object, JsonValue};

fn s<'a>(value: &'a JsonValue, key: &str) -> &'a str { value[key].as_str().unwrap_or("") }

pub fn setting(input: &JsonValue) -> Option<JsonValue> {
    let spec = &input["setting"];
    let value = if input["value"].is_null() { &spec["default"] } else { &input["value"] };
    let options = &spec["options"];
    Some(match s(spec, "type") {
        "boolean" => value.as_bool().unwrap_or(false).into(),
        "number" | "slider" => {
            let slider = s(spec, "type") == "slider";
            let min = spec["min"].as_f64().unwrap_or(if slider { 0.0 } else { f64::MIN });
            let max = spec["max"].as_f64().unwrap_or(if slider { 100.0 } else { f64::MAX });
            let mut number = value.as_f64().or_else(|| value.as_str()?.parse::<f64>().ok()).unwrap_or(0.0);
            if let Some(step) = spec["step"].as_f64().or(if slider { Some(1.0) } else { None }) {
                let base = spec["min"].as_f64().unwrap_or(0.0);
                number = base + ((number - base) / step).round() * step;
            }
            number.max(min).min(max).into()
        }
        "select" => options.members().find(|item| item["value"] == *value)
            .or_else(|| options.members().find(|item| item["value"] == spec["default"]))
            .or_else(|| options.members().next()).map(|item| item["value"].clone()).unwrap_or(JsonValue::Null),
        "multiselect" | "sortable" => {
            let mut selected = JsonValue::new_array();
            for item in value.members() {
                if options.members().any(|option| option["value"] == *item) && !selected.members().any(|existing| existing == item) {
                    selected.push(item.clone()).ok()?;
                }
            }
            if s(spec, "type") == "sortable" && spec["toggleable"].as_bool() == Some(false) {
                for option in options.members() {
                    if !selected.members().any(|item| item == &option["value"]) { selected.push(option["value"].clone()).ok()?; }
                }
            }
            selected
        }
        _ => value.as_str().unwrap_or("").into(),
    })
}

pub fn audio_book(input: &JsonValue) -> Option<JsonValue> {
    let id = s(input, "id");
    let tracks = if input["tracks"].is_array() { input["tracks"].clone() } else {
        let mut items = JsonValue::new_array();
        items.push(input["track"].clone()).ok()?;
        items
    };
    let selected = input["index"].as_usize().unwrap_or(0).min(tracks.len().checked_sub(1)?);
    let mut chapters = JsonValue::new_array();
    let mut duration = 0.0;
    for (index, track) in tracks.members().enumerate() {
        let source = if track["source"].is_object() { &track["source"] } else { track };
        let url = source["url"].as_str()?;
        let seconds = track["durationMs"].as_f64().unwrap_or(0.0) / 1000.0;
        let track_id = track["id"].as_str().map(str::to_owned).unwrap_or_else(|| index.to_string());
        chapters.push(object!{id:format!("music:{}:{}",id,track_id),index:index,title:s(track,"title"),duration:seconds,
            source:{type:"url",value:url},music:{cover:s(track,"coverUrl"),artist:s(track,"artist"),album:s(track,"album"),
                trackId:track_id,headers:source["headers"].clone(),description:s(track,"description"),autoNext:input["autoNext"].as_bool().unwrap_or(true),
                cues:JsonValue::new_array(),versions:JsonValue::new_array()}}).ok()?;
        duration += seconds;
    }
    let current = &chapters[selected];
    Some(object!{id:format!("music:{}:qy",id),contentType:"audio",title:current["title"].clone(),
        author:current["music"]["artist"].clone(),narrator:"",cover:current["music"]["cover"].clone(),category:"music",intro:current["music"]["album"].clone(),
        totalDuration:duration,chapterCount:chapters.len(),rating:0,tags:JsonValue::new_array(),bookUrl:"",sourceUrl:"",tocComplete:true,chapters:chapters})
}

pub fn source_result(input: &JsonValue) -> Option<JsonValue> {
    let value = &input["value"];
    if value["error"].is_object() { return None; }
    let stage = input["stage"].as_str()?;
    let address = s(input,"address");
    match stage {
        "search" | "explore" => {
            let items = if value.is_array() { value } else if value["items"].is_array() { &value["items"] } else { &value["books"] };
            let mut books = JsonValue::new_array();
            for item in items.members() {
                let mut variables = if item["variables"].is_object() { item["variables"].clone() } else { object!{} };
                variables["qyBookUrl"] = s(item,"bookUrl").into();
                books.push(object!{name:s(item,"name"),author:s(item,"author"),coverUrl:s(item,"coverUrl"),
                    bookUrl:s(item,"bookUrl"),intro:s(item,"intro"),kind:s(item,"kind"),
                    lastChapter:item["latestChapterTitle"].as_str().unwrap_or(s(item,"latestChapter")),
                    wordCount:s(item,"wordCount"),sourceName:s(input,"sourceName"),sourceUrl:s(input,"sourceUrl"),
                    contentType:item["mediaType"].as_str().unwrap_or(s(input,"mediaType")),variables:variables}).ok()?;
            }
            Some(object!{books:books,nextUrl:if value["hasMore"].as_bool().unwrap_or(false) {address} else {""}})
        }
        "detail" => Some(object!{name:s(value,"name"),author:s(value,"author"),coverUrl:s(value,"coverUrl"),
            intro:s(value,"intro"),kind:s(value,"kind"),wordCount:s(value,"wordCount"),
            lastChapter:value["latestChapterTitle"].as_str().unwrap_or(s(value,"latestChapter")),
            tocUrl:value["tocUrl"].as_str().unwrap_or(address),variables:object!{qyBookUrl:address}}),
        "toc" => {
            let items = if value.is_array() { value } else { &value["chapters"] };
            let mut result = JsonValue::new_array();
            for item in items.members() {
                result.push(object!{name:s(item,"title"),url:s(item,"url"),isVip:item["isVip"].as_bool().unwrap_or(false),
                    duration:item["durationMs"].as_f64().unwrap_or(0.0)/1000.0,variables:object!{variable:s(item,"variable")}}).ok()?;
            }
            Some(result)
        }
        "content" => {
            let media = s(input,"mediaType");
            let text = if media=="text" { value.as_str().unwrap_or(value["text"].as_str().unwrap_or(s(value,"html"))) } else {""};
            let audio = if media=="audio" { value.as_str().unwrap_or(value["audioUrl"].as_str().unwrap_or(s(value,"url"))) } else {""};
            let mut images = JsonValue::new_array();
            let rows = if value.is_array() { value } else { &value["images"] };
            for row in rows.members() { images.push(row.as_str().unwrap_or(row["url"].as_str().unwrap_or(s(row,"src")))).ok()?; }
            Some(object!{title:"",content:text,richContent:text,audioUrl:audio,imageUrls:images,mediaType:media,
                requestHeaders: if value["headers"].is_object() {value["headers"].clone()} else {object!{}},
                nextContentUrl:"",variables:object!{},interactions:JsonValue::new_array(),imageSizes:JsonValue::new_array(),videoUrl:"",hasInteractions:false})
        }
        _ => None,
    }
}

pub fn manifest(value: &JsonValue) -> Option<JsonValue> {
    if value["format"].as_str()? != "qyplugin" || value["formatVersion"].as_u32()? != 1 { return None; }
    let id = value["id"].as_str()?;
    if id.len() < 3 || id.len() > 64 || !id.as_bytes()[0].is_ascii_alphanumeric() ||
        !id.bytes().all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b"._-".contains(&b)) { return None; }
    let runtime = value["runtime"].as_str()?;
    if !matches!(runtime,"js"|"html") { return None; }
    let name = value["name"].as_str()?;
    let version = value["version"].as_str()?;
    let main = value["main"].as_str().unwrap_or("");
    if runtime == "js" && (main.is_empty() || !main.ends_with(".js")) { return None; }
    let contributes = &value["contributes"];
    if !contributes.is_object() { return None; }
    let mut capabilities = JsonValue::new_array();
    let mut panels = JsonValue::new_array();
    for key in ["tools", "homeTabs", "readerActions"] {
        for panel in contributes[key].members() {
            if panel["panel"].is_string() {
                panels.push(object! { id: panel["id"].clone(), title: panel["title"].clone(),
                    path: panel["panel"].clone(), handler: panel["handler"].as_str().unwrap_or(""), kind: key }).ok()?;
            }
        }
    }
    let mut sources = JsonValue::new_array();
    for source in contributes["contentSources"].members() { sources.push(source.clone()).ok()?; }
    if contributes["contentSource"].is_object() { sources.push(contributes["contentSource"].clone()).ok()?; }
    if !sources.is_empty() { capabilities.push("bookSource").ok()?; }
    if !contributes["interaction"].is_null() || !contributes["contentProcessor"].is_null() {
        capabilities.push("paragraphComment").ok()?;
    }
    if !panels.is_empty() { capabilities.push("tools").ok()?; }
    if capabilities.is_empty() { return None; }
    Some(object! {id: id, name: name, version: version, active: false, capabilities: capabilities,
        storage: value["permissions"].members().any(|p| p == "storage"), data: "", script: "", host: "",
        qy: object! {runtime: runtime, main: main, permissions: if value["permissions"].is_array() { value["permissions"].clone() } else { JsonValue::new_array() },
            domains: if value["domains"].is_array() { value["domains"].clone() } else { JsonValue::new_array() }, panels: panels, settings: value["settings"].clone(),
            actions: value["actions"].clone(), sources: sources, contributes: contributes.clone()} })
}
