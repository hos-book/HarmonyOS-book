use super::{borrowed, Buffer, InputText};
use std::fs::{self, File};
use std::io::Read;

// Keep the platform decoder responsible for EXIF orientation and uncommon formats.
fn dimensions(data: &[u8]) -> Option<[u32; 2]> {
    let be16 = |p: usize| u16::from_be_bytes([data[p], data[p + 1]]) as u32;
    let le16 = |p: usize| u16::from_le_bytes([data[p], data[p + 1]]) as u32;
    let le24 = |p: usize| le16(p) | ((data[p + 2] as u32) << 16);
    if data.starts_with(b"\x89PNG\r\n\x1a\n") && data.len() >= 24 {
        return Some([(be16(16) << 16) | be16(18), (be16(20) << 16) | be16(22)]);
    }
    if data.starts_with(b"GIF") && data.len() >= 10 {
        return Some([le16(6), le16(8)]);
    }
    if data.starts_with(b"RIFF") && data.len() >= 30 && &data[8..12] == b"WEBP" {
        return match &data[12..16] {
            b"VP8X" => Some([1 + le24(24), 1 + le24(27)]),
            b"VP8L" if data[20] == 0x2f => Some([1 + (le16(21) & 0x3fff), 1 + ((le24(22) >> 6) & 0x3fff)]),
            b"VP8 " if data[23..26] == [0x9d, 1, 0x2a] => Some([le16(26) & 0x3fff, le16(28) & 0x3fff]),
            _ => None,
        };
    }
    if data.starts_with(&[0xff, 0xd8]) {
        let mut p = 2;
        while p + 9 <= data.len() && data[p] == 0xff {
            match data[p + 1] {
                0xc0..=0xc3 => return Some([be16(p + 7), be16(p + 5)]),
                0xe1 | 0xda | 0xd9 => return None,
                _ => p += 2 + be16(p + 2) as usize,
            }
        }
    }
    None
}

// Each row: source top, source height, decoded width, decoded height.
#[no_mangle]
pub extern "C" fn hsda_comic_image_tiles(width: u32, height: u32, target_width: u32) -> Buffer<u32> {
    let decoded_width = target_width.min(width).min(4096).max(1);
    let output_height = (1024 * 1024 / decoded_width).min(2048);
    let source_height = (output_height as u64 * width as u64 / decoded_width as u64) as u32;
    // Even source boundaries preserve WebP chroma alignment between neighboring regions.
    let step = source_height.min(2048).min(4 * 1024 * 1024 / width).max(2) / 2 * 2;
    let mut rows = Vec::new();
    let mut top = 0;
    while top < height {
        let part = step.min(height - top);
        let decoded_height = ((part as u64 * decoded_width as u64 + width as u64 / 2) / width as u64).max(1) as u32;
        rows.extend([top, part, decoded_width, decoded_height]);
        top += part;
    }
    Buffer::from_vec(rows)
}

// Each row: byte length (low, high), modification time in seconds, width, height.
#[no_mangle]
pub unsafe extern "C" fn hsda_comic_images(
    input: *const InputText, count: usize, need_size: *const u8,
) -> Buffer<u32> {
    let mut rows = Vec::with_capacity(count * 5);
    let mut header = [0u8; 4096];
    for (item, &read_size) in borrowed(input, count).iter().zip(borrowed(need_size, count)) {
        let path = String::from_utf16_lossy(borrowed(item.data, item.len));
        let Ok(meta) = fs::metadata(&path) else {
            rows.extend([0; 5]);
            continue;
        };
        if !meta.is_file() { rows.extend([0; 5]); continue; }
        let size = meta.len();
        let modified = meta.modified().ok()
            .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok())
            .map_or(0, |d| d.as_secs() as u32);
        rows.extend([size as u32, (size >> 32) as u32, modified]);
        if read_size == 0 || size == 0 {
            rows.extend([0, 0]);
        } else {
            let len = File::open(path).and_then(|mut f| f.read(&mut header)).unwrap_or(0);
            let [w, h] = dimensions(&header[..len])
                .filter(|&[w, h]| w <= 65535 && h <= 1_000_000)
                .unwrap_or_default();
            rows.extend([w, h]);
        }
    }
    Buffer::from_vec(rows)
}
