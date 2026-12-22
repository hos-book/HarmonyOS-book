use super::{borrowed, free, scheduling, source, usage, Buffer, InputText};
use hsda_ebook_core::archive;
use hsda_text_core::reader;

#[no_mangle]
pub unsafe extern "C" fn hsda_doubles_free(buffer: Buffer<f64>) {
    free(buffer);
}

#[no_mangle]
pub unsafe extern "C" fn hsda_zip_directory(
    data: *const u8, data_len: usize,
    count: u32,
) -> Buffer<f64> {
    let data = borrowed(data, data_len);
    Buffer::from_vec(archive::directory(data, count as usize).unwrap_or_else(|code| vec![code as f64]))
}

#[no_mangle]
pub unsafe extern "C" fn hsda_mobi_offsets(
    table: *const u8, table_len: usize,
    size: u32,
) -> Buffer<u32> {
    let table = borrowed(table, table_len);
    Buffer::from_vec(archive::mobi_offsets(table, size as usize).unwrap_or_default())
}

#[no_mangle]
pub unsafe extern "C" fn hsda_mobi_metadata(
    header: *const u8, header_len: usize,
    length: u32,
) -> Buffer<u32> {
    let header = borrowed(header, header_len);
    Buffer::from_vec(archive::mobi_metadata(header, length as usize).unwrap_or_default())
}

#[no_mangle]
pub unsafe extern "C" fn hsda_mobi_record_spans(
    data: *const u8, data_len: usize,
    lengths: *const u32, lengths_len: usize,
    flags: u32,
) -> Buffer<u32> {
    let data = borrowed(data, data_len);
    let lengths = borrowed(lengths, lengths_len);
    Buffer::from_vec(archive::record_spans(data, lengths, flags).unwrap_or_default())
}

#[no_mangle]
pub unsafe extern "C" fn hsda_mobi_flows(
    data: *const u8, data_len: usize,
    maximum: u32,
) -> Buffer<u32> {
    let data = borrowed(data, data_len);
    Buffer::from_vec(archive::flows(data, maximum as usize).unwrap_or_default())
}

#[no_mangle]
pub unsafe extern "C" fn hsda_import_sections(
    content: *const u16, content_len: usize,
) -> Buffer<u32> {
    let content = borrowed(content, content_len);
    Buffer::from_vec(super::import::sections(content))
}

#[no_mangle]
pub unsafe extern "C" fn hsda_import_images(
    html: *const u16, html_len: usize,
    hybrid: bool,
) -> Buffer<u32> {
    let html = borrowed(html, html_len);
    Buffer::from_vec(super::import::images(html, hybrid))
}

#[no_mangle]
pub unsafe extern "C" fn hsda_download_payload(
    data: *const u8, data_len: usize,
) -> f64 {
    let data = borrowed(data, data_len);
    scheduling::download_payload(data) as f64
}

#[no_mangle]
pub unsafe extern "C" fn hsda_download_batch_size(
    pending: u32,
    running: u32,
    limit: u32,
) -> f64 {
    
    pending.min(limit.saturating_sub(running)) as f64
}

#[no_mangle]
pub unsafe extern "C" fn hsda_mobi_file_positions(
    html: *const u16, html_len: usize,
    positions: *const f64, positions_len: usize,
    utf8: bool,
) -> Buffer<u32> {
    let html = borrowed(html, html_len);
    let positions = borrowed(positions, positions_len);
    Buffer::from_vec(archive::file_positions(html, positions, utf8))
}

#[no_mangle]
pub unsafe extern "C" fn hsda_reader_heading_end(
    prefix: *const u16, prefix_len: usize,
    title: *const u16, title_len: usize,
    length: u32,
) -> f64 {
    let prefix = borrowed(prefix, prefix_len);
    let title = borrowed(title, title_len);
    reader::heading_end(prefix, title, length as usize) as f64
}

#[no_mangle]
pub unsafe extern "C" fn hsda_reader_bottom_alignment(
    parts: *const f64, parts_len: usize, height: f64,
) -> Buffer<f64> {
    Buffer::from_vec(reader::bottom_alignment(borrowed(parts, parts_len), height))
}

#[no_mangle]
pub unsafe extern "C" fn hsda_reader_flow(
    parts: *const f64, parts_len: usize,
    height: f64, tail_start: u32, card: f64,
) -> Buffer<f64> {
    let parts = borrowed(parts, parts_len);
    Buffer::from_vec(reader::flow(parts, height, tail_start as usize, card))
}

#[no_mangle]
pub unsafe extern "C" fn hsda_reader_page_layout(
    pages: *const u32, pages_len: usize,
    ranges: *const u32, ranges_len: usize,
    lines: *const f64, lines_len: usize,
    geometry: *const f64, geometry_len: usize,
    indents: *const u32, indents_len: usize,
    display_len: u32,
    source_len: u32,
    stacked: bool,
) -> Buffer<f64> {
    let pages = borrowed(pages, pages_len);
    let ranges = borrowed(ranges, ranges_len);
    let lines = borrowed(lines, lines_len);
    let geometry = borrowed(geometry, geometry_len);
    let indents = borrowed(indents, indents_len);
    Buffer::from_vec(reader::page_layout(pages, ranges, lines, geometry, indents, display_len, source_len, stacked))
}

#[no_mangle]
pub unsafe extern "C" fn hsda_usage_totals(
    rows: *const f64, rows_len: usize,
    lifetime: *const f64, lifetime_len: usize,
    today: u32,
    year: u32,
) -> Buffer<f64> {
    let rows = borrowed(rows, rows_len);
    let lifetime = borrowed(lifetime, lifetime_len);
    Buffer::from_vec(usage::aggregate(rows, lifetime, today, year))
}

#[no_mangle]
pub unsafe extern "C" fn hsda_cache_eviction_order(
    times: *const f64, times_len: usize,
) -> Buffer<u32> {
    let times = borrowed(times, times_len);
    Buffer::from_vec(scheduling::eviction_order(times))
}

#[no_mangle]
pub unsafe extern "C" fn hsda_speech_prefetch_count(
    durations: *const f64, durations_len: usize,
    target: f64,
    concurrency: u32,
) -> f64 {
    let durations = borrowed(durations, durations_len);
    scheduling::prefetch(durations, target, concurrency as usize) as f64
}

#[no_mangle]
pub unsafe extern "C" fn hsda_download_status(
    states: *const u8, states_len: usize,
    paused: bool,
) -> f64 {
    let states = borrowed(states, states_len);
    scheduling::download_status(states, paused) as f64
}

#[no_mangle]
pub unsafe extern "C" fn hsda_source_unique(
    keys: *const InputText, keys_len: usize,
    tiers: *const u8, tiers_len: usize,
) -> Buffer<u32> {
    let keys = borrowed(keys, keys_len).iter().map(|s| borrowed(s.data, s.len)).collect::<Vec<_>>();
    let tiers = borrowed(tiers, tiers_len);
    Buffer::from_vec(scheduling::unique(&keys, tiers))
}

#[no_mangle]
pub unsafe extern "C" fn hsda_source_arithmetic(
    names: *const InputText, names_len: usize,
    rule: *const u16, rule_len: usize,
    values: *const f64, values_len: usize,
) -> f64 {
    let names = borrowed(names, names_len).iter().map(|s| borrowed(s.data, s.len)).collect::<Vec<_>>();
    let rule = borrowed(rule, rule_len);
    let values = borrowed(values, values_len);
    source::arithmetic(rule, &names, values).unwrap_or(f64::NAN)
}

#[no_mangle]
pub unsafe extern "C" fn hsda_source_toc_mode(
    title: *const u16, title_len: usize,
    url: *const u16, url_len: usize,
) -> f64 {
    let title = borrowed(title, title_len);
    let url = borrowed(url, url_len);
    source::toc_mode(title, url) as f64
}

#[no_mangle]
pub unsafe extern "C" fn hsda_zip_footer(
    data: *const u8, data_len: usize,
    part: u32,
) -> Buffer<f64> {
    let data = borrowed(data, data_len);
    Buffer::from_vec(archive::footer(data, part).unwrap_or_else(|code| vec![code as f64]))
}

#[no_mangle]
pub unsafe extern "C" fn hsda_mobi_header(
    data: *const u8, data_len: usize,
    count: u32,
    maximum: u32,
) -> Buffer<u32> {
    let data = borrowed(data, data_len);
    Buffer::from_vec(archive::header(data, count as usize, maximum as usize).unwrap_or_else(|| vec![1]))
}

#[no_mangle]
pub unsafe extern "C" fn hsda_mobi_count(
    data: *const u8, data_len: usize,
    size: u32,
) -> f64 {
    let data = borrowed(data, data_len);
    archive::record_count(data, size as usize).unwrap_or(0) as f64
}

#[no_mangle]
pub unsafe extern "C" fn hsda_medal_progress(
    records: *const f64, records_len: usize,
    local_seconds: f64,
    remote_seconds: f64,
    awarded_at: f64,
) -> Buffer<f64> {
    let records = borrowed(records, records_len);
    Buffer::from_vec(super::medals::progress(records, local_seconds, remote_seconds, awarded_at))
}

#[no_mangle]
pub unsafe extern "C" fn hsda_medal_contributions(
    keys: *const InputText, keys_len: usize,
    seconds: *const f64, seconds_len: usize,
) -> Buffer<f64> {
    let keys = borrowed(keys, keys_len).iter().map(|s| borrowed(s.data, s.len)).collect::<Vec<_>>();
    let seconds = borrowed(seconds, seconds_len);
    Buffer::from_vec(super::medals::contributions(&keys, seconds))
}
