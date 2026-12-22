use json::JsonValue;
use std::fs::{self, File, OpenOptions};
use std::io::{self, Read, Seek, SeekFrom, Write};
use std::path::{Component, Path, PathBuf};

fn invalid() -> io::Error { io::Error::new(io::ErrorKind::InvalidData, "continuation_package") }
fn field<'a>(value: &'a JsonValue, key: &str) -> io::Result<&'a str> {
    value[key].as_str().ok_or_else(invalid)
}

fn paths(root: &Path, directory: &Path, output: &mut Vec<PathBuf>) -> io::Result<()> {
    if directory.is_dir() {
        for entry in fs::read_dir(directory)? {
            let entry = entry?;
            if entry.file_type()?.is_dir() { paths(root, &entry.path(), output)?; }
            else if entry.file_type()?.is_file() {
                output.push(entry.path().strip_prefix(root).map_err(|_| invalid())?.to_owned());
            }
        }
    }
    Ok(())
}

fn footer(file: &mut File, data: &JsonValue) -> io::Result<()> {
    let mut data = data.clone();
    if !data["book"]["id"].as_str().unwrap_or("").starts_with("import_") {
        for chapter in data["book"]["chapters"].members_mut() {
            if let Some(origin) = chapter["originSourceValue"].as_str().filter(|value| !value.is_empty()) {
                let origin = origin.to_owned();
                chapter["source"]["type"] = "url".into();
                chapter["source"]["value"] = origin.into();
            }
        }
    }
    let text = data.dump();
    file.write_all(text.as_bytes())?;
    file.write_all(&(text.len() as u64).to_le_bytes())?;
    file.write_all(b"JTCE")
}

fn read_footer(file: &mut File) -> io::Result<(JsonValue, u64)> {
    let size = file.metadata()?.len();
    if size < 20 { return Err(invalid()); }
    file.seek(SeekFrom::End(-12))?;
    let mut trailer = [0u8; 12];
    file.read_exact(&mut trailer)?;
    if &trailer[8..] != b"JTCE" { return Err(invalid()); }
    let length = u64::from_le_bytes(trailer[..8].try_into().map_err(|_| invalid())?);
    let start = size.checked_sub(12 + length).ok_or_else(invalid)?;
    file.seek(SeekFrom::Start(start))?;
    let mut text = String::new();
    file.take(length).read_to_string(&mut text)?;
    let data = json::parse(&text).map_err(|_| invalid())?;
    if data["version"].as_u32() != Some(1) { return Err(invalid()); }
    Ok((data, start))
}

fn prepare(request: &JsonValue) -> io::Result<String> {
    let root = Path::new(field(request, "root")?);
    let destination = field(request, "path")?;
    let data = &request["data"];
    let id = field(&data["book"], "id")?;
    let mut assets = Vec::new();
    if id.starts_with("import_") {
        paths(root, &root.join("ebooks").join(id), &mut assets)?;
        paths(root, &root.join("audio").join(id), &mut assets)?;
    }
    let cover = data["book"]["cover"].as_str().unwrap_or("").trim_start_matches("file://");
    if let Ok(relative) = Path::new(cover).strip_prefix(root) {
        if Path::new(cover).is_file() && !assets.iter().any(|item| item == relative) {
            assets.push(relative.to_owned());
        }
    }
    let mut file = File::create(destination)?;
    file.write_all(b"JTC1")?;
    for relative in assets {
        let name = relative.to_string_lossy().replace('\\', "/");
        let mut source = File::open(root.join(&relative))?;
        let size = source.metadata()?.len();
        file.write_all(&(name.len() as u32).to_le_bytes())?;
        file.write_all(name.as_bytes())?;
        file.write_all(&size.to_le_bytes())?;
        if io::copy(&mut source.take(size), &mut file)? != size { return Err(invalid()); }
    }
    file.write_all(&0u32.to_le_bytes())?;
    footer(&mut file, data)?;
    Ok(destination.to_owned())
}

fn update(request: &JsonValue) -> io::Result<String> {
    let path = field(request, "path")?;
    let mut file = OpenOptions::new().read(true).write(true).open(path)?;
    let (_, start) = read_footer(&mut file)?;
    file.set_len(start)?;
    file.seek(SeekFrom::Start(start))?;
    footer(&mut file, &request["data"])?;
    Ok(path.to_owned())
}

fn rebase(value: &mut JsonValue, old: &str, new: &str) {
    match value {
        JsonValue::String(text) => { *text = text.replace(old, new); }
        JsonValue::Short(text) => {
            let rewritten = text.as_str().replace(old, new);
            *value = rewritten.into();
        }
        JsonValue::Array(items) => { for item in items { rebase(item, old, new); } }
        JsonValue::Object(items) => { for (_, item) in items.iter_mut() { rebase(item, old, new); } }
        _ => {}
    }
}

fn asset_path(root: &Path, name: &str, id: &str) -> io::Result<PathBuf> {
    let relative = Path::new(name);
    let normal = relative.components().all(|part| matches!(part, Component::Normal(_)));
    let allowed = name.starts_with(&format!("ebooks/{id}/")) ||
        name.starts_with(&format!("audio/{id}/")) || name.starts_with("covers/");
    if !normal || !allowed { return Err(invalid()); }
    Ok(root.join(relative))
}

fn restore(request: &JsonValue) -> io::Result<String> {
    let mut file = File::open(field(request, "path")?)?;
    let (mut data, end) = read_footer(&mut file)?;
    let old = field(&data, "sourceRoot")?.to_owned();
    if old.is_empty() { return Err(invalid()); }
    let root = field(request, "root")?;
    let id = field(&data["book"], "id")?.to_owned();
    let chapter = data["position"]["resourceIndex"].as_usize().unwrap_or(0);
    let current_path = data["book"]["chapters"][chapter]["source"]["value"]
        .as_str().unwrap_or("").trim_start_matches("file://").replace(&old, root);
    let mut offset = data["position"]["charOffset"].as_usize().unwrap_or(0) as i64;
    file.seek(SeekFrom::Start(0))?;
    let mut magic = [0u8; 4];
    file.read_exact(&mut magic)?;
    if &magic != b"JTC1" { return Err(invalid()); }
    loop {
        file.read_exact(&mut magic)?;
        let length = u32::from_le_bytes(magic) as usize;
        if length == 0 { break; }
        if file.stream_position()? + length as u64 + 8 > end { return Err(invalid()); }
        let mut bytes = vec![0; length];
        file.read_exact(&mut bytes)?;
        let name = String::from_utf8(bytes).map_err(|_| invalid())?;
        let destination = asset_path(Path::new(root), &name, &id)?;
        let mut size = [0u8; 8];
        file.read_exact(&mut size)?;
        let size = u64::from_le_bytes(size);
        if size > end.saturating_sub(file.stream_position()?) { return Err(invalid()); }
        fs::create_dir_all(destination.parent().ok_or_else(invalid)?)?;
        let text = matches!(destination.extension().and_then(|ext| ext.to_str()),
            Some("txt" | "json" | "html" | "xhtml" | "css"));
        if text {
            let mut content = String::new();
            (&mut file).take(size).read_to_string(&mut content)?;
            if destination == Path::new(&current_path) && old != root {
                let prefix: Vec<u16> = content.encode_utf16().take(offset as usize).collect();
                let count = String::from_utf16_lossy(&prefix).matches(&old).count() as i64;
                offset += count * (root.encode_utf16().count() as i64 - old.encode_utf16().count() as i64);
            }
            fs::write(destination, content.replace(&old, root))?;
        } else {
            let mut output = File::create(destination)?;
            if io::copy(&mut (&mut file).take(size), &mut output)? != size { return Err(invalid()); }
        }
    }
    rebase(&mut data["book"], &old, root);
    if data["position"].is_object() { data["position"]["charOffset"] = offset.into(); }
    data["sourceRoot"] = root.into();
    Ok(data.dump())
}

pub fn transfer(input: &[u16]) -> io::Result<String> {
    let request = json::parse(&String::from_utf16_lossy(input)).map_err(|_| invalid())?;
    match field(&request, "operation")? {
        "prepare" => prepare(&request),
        "update" => update(&request),
        "restore" => restore(&request),
        _ => Err(invalid()),
    }
}
