import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { BookCoverImageService } from './BookCoverImageService';
import { Kf8BookText } from './Kf8BookText';
import { MobiHuffDecoder } from './MobiHuffDecoder';
import { decodeMobiBatch, mobiMetadata, mobiOffsets, mobiRecordSpans, mobiFlows, importImages,
  mobiHeader, mobiCount } from 'libhsda_core.so';

export class MobiBookInfo {
  title: string = '';
  author: string = '';
  textLength: number = 0;
  cover: string = '';
  coverOffset: number = -1;
  thumbnailOffset: number = -1;
  encoding: string = 'utf-8';
  firstImageRecord: number = -1;
  textRecords: number = 0;
  recordOffsets: number[] = [];
  kf8: boolean = false;
  hybridHeaderRecord: number = -1;
  recordSize: number = 0;
  compression: number = 0;
  recordFlags: number = 0;
  flowRecord: number = 0;
  flowCount: number = 0;
  huffRecord: number = 0;
  huffCount: number = 0;
}

class MobiTextLayout {
  bodyLength: number;
  totalLength: number;
  constructor(length: number) { this.bodyLength = length; this.totalLength = length; }
}

/** Bounded MOBI6/KF8 reads; hybrid MOBI uses its legacy rendition. */
export class MobiBookParser {
  static readonly MAX_FILE_BYTES: number = 128 * 1024 * 1024;
  static readonly MAX_TEXT_BYTES: number = 32 * 1024 * 1024;

  private static invalid(): Error { return new Error('import_mobi_invalid'); }

  private static async readBytes(fd: number, offset: number, length: number,
    limit: number = 1024 * 1024): Promise<Uint8Array> {
    if (length <= 0 || length > limit) throw MobiBookParser.invalid();
    const bytes = new Uint8Array(length);
    let read = 0;
    while (read < length) {
      const buffer = new ArrayBuffer(length - read);
      const count = await fileIo.read(fd, buffer, { offset: offset + read, length: length - read });
      if (count <= 0) throw MobiBookParser.invalid();
      bytes.set(new Uint8Array(buffer, 0, count), read);
      read += count;
    }
    return bytes;
  }

  private static decode(bytes: Uint8Array, encoding: string): string {
    return util.TextDecoder.create(encoding).decodeToString(bytes).replace(/\u0000/g, '').trim();
  }

  /** recindex is one-based and relative to the first image record. */
  static async readImage(fd: number, info: MobiBookInfo, recindex: number): Promise<ArrayBuffer> {
    const record = info.firstImageRecord + recindex - 1;
    if (!Number.isInteger(recindex) || recindex < 1 || info.firstImageRecord <= info.textRecords ||
      record < info.firstImageRecord || record + 1 >= info.recordOffsets.length) {
      throw new Error('import_mobi_image_missing');
    }
    const length = info.recordOffsets[record + 1] - info.recordOffsets[record];
    if (length <= 0 || length > 20 * 1024 * 1024) throw new Error('import_mobi_image_limit');
    return (await MobiBookParser.readBytes(fd, info.recordOffsets[record], length, 20 * 1024 * 1024)).buffer;
  }

  private static metadata(header: Uint8Array, headerLength: number, encoding: string): MobiBookInfo {
    const info = new MobiBookInfo();
    info.encoding = encoding;
    const fields = new Uint32Array(mobiMetadata(header, headerLength));
    if (fields.length === 0) throw MobiBookParser.invalid();
    if (fields[1] > 0) info.title = MobiBookParser.decode(header.subarray(fields[0], fields[0] + fields[1]), encoding);
    if (fields[2] === 0) return info;
    for (let i = 3; i < fields.length; i += 3) {
      const type = fields[i];
      const field = fields[i + 1];
      if (type === 100 || type === 503) {
        const value = MobiBookParser.decode(header.subarray(field, fields[i + 2]), encoding);
        if (type === 100 && !info.author) info.author = value;
        if (type === 503 && value) info.title = value;
      } else if (type === 121) info.hybridHeaderRecord = field;
      else if (type === 201) info.coverOffset = field;
      else if (type === 202) info.thumbnailOffset = field;
    }
    info.title = info.title.substring(0, 512);
    info.author = info.author.substring(0, 512);
    return info;
  }

  private static async extractCover(fd: number, firstImage: number, offsets: number[], textRecords: number,
    info: MobiBookInfo, directory: string): Promise<string> {
    if (directory.length === 0 || firstImage <= textRecords || firstImage >= offsets.length - 1) return '';
    const candidates: number[] = [];
    if (info.coverOffset >= 0) candidates.push(firstImage + info.coverOffset);
    if (info.thumbnailOffset >= 0) candidates.push(firstImage + info.thumbnailOffset);
    // Older MOBI books may omit EXTH cover metadata and use the first image as their cover.
    if (candidates.length === 0) candidates.push(firstImage);
    for (const record of candidates) {
      if (record < firstImage || record >= offsets.length - 1) continue;
      const length = offsets[record + 1] - offsets[record];
      if (length <= 0 || length > 16 * 1024 * 1024) continue;
      try {
        const bytes = await MobiBookParser.readBytes(fd, offsets[record], length, 16 * 1024 * 1024);
        const cover = await BookCoverImageService.decode(bytes.buffer, directory);
        if (cover.length > 0) return cover;
      } catch (_error) {
        // A broken optional image must not prevent the book text from being imported.
        await fileIo.unlink(`${directory}/cover.jpg`).catch((): void => {});
      }
    }
    return '';
  }

  private static async textLayout(info: MobiBookInfo,
    load: (index: number) => Promise<Uint8Array>): Promise<MobiTextLayout> {
    const layout = new MobiTextLayout(info.textLength);
    if (!info.kf8) return layout;
    const record = info.flowRecord;
    if (record === 0 || record === 0xFFFFFFFF) {
      if (info.flowCount > 1) throw MobiBookParser.invalid();
      return layout;
    }
    const table = await load(record);
    const lengths = new Uint32Array(mobiFlows(table, MobiBookParser.MAX_TEXT_BYTES));
    if (lengths.length === 0) throw MobiBookParser.invalid();
    if (lengths.length === 1) throw new Error('import_mobi_size');
    layout.bodyLength = lengths[0];
    layout.totalLength = lengths[1];
    return layout;
  }

  private static bookInfo(header: Uint8Array, offsets: number[]): MobiBookInfo {
    const fields = new Uint32Array(mobiHeader(header, offsets.length - 1, MobiBookParser.MAX_TEXT_BYTES));
    if (fields[0] === 1) throw MobiBookParser.invalid();
    if (fields[0] === 2) throw new Error('import_mobi_encrypted');
    if (fields[0] === 3) throw new Error('import_mobi_kf8');
    if (fields[0] === 4) throw new Error('import_mobi_compression');
    if (fields[0] === 5) throw new Error('import_mobi_encoding');
    if (fields[0] === 6) throw new Error('import_mobi_size');
    const info = MobiBookParser.metadata(header, fields[1], fields[4] === 65001 ? 'utf-8' : 'windows-1252');
    info.recordOffsets = offsets;
    info.kf8 = fields[2] === 8;
    info.compression = fields[3];
    info.textRecords = fields[5];
    info.recordSize = fields[6];
    info.textLength = fields[7];
    info.firstImageRecord = fields[1] >= 96 ? fields[8] : -1;
    info.recordFlags = fields[9];
    info.flowRecord = fields[10];
    info.flowCount = fields[11];
    info.huffRecord = fields[12];
    info.huffCount = fields[13];
    return info;
  }

  /** Match legacy SVG images to the shared resources through Kindle source IDs. */
  static async readHybridImageReferences(fd: number, info: MobiBookInfo): Promise<Map<string, number>> {
    const references = new Map<string, number>();
    const record = info.hybridHeaderRecord;
    if (info.kf8 || record <= info.textRecords || record + 1 >= info.recordOffsets.length) return references;
    const offsets = info.recordOffsets.slice(record);
    const header = await MobiBookParser.readBytes(fd, offsets[0], offsets[1] - offsets[0]);
    const hybrid = MobiBookParser.bookInfo(header, offsets);
    if (!hybrid.kf8) return references;
    let pending = '';
    await MobiBookParser.readText(fd, header, hybrid, async (text: string): Promise<void> => {
      pending += text;
      const end = pending.lastIndexOf('>') + 1;
      const complete = pending.substring(0, end);
      pending = pending.substring(end);
      const images = new Uint32Array(importImages(complete, true));
      for (let i = 0; i < images.length; i += 4) {
        const id = complete.substring(images[i], images[i + 1]);
        references.set(id, parseInt(complete.substring(images[i + 2], images[i + 3]), 32));
      }
    }, true);
    return references;
  }

  static async read(uri: string,
    consume?: (text: string, info: MobiBookInfo, percent: number) => Promise<void>,
    coverDirectory: string = ''): Promise<MobiBookInfo> {
    const file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
    try {
      const size = (await fileIo.stat(file.fd)).size;
      if (size > MobiBookParser.MAX_FILE_BYTES) throw new Error('import_mobi_size');
      if (size < 94) throw MobiBookParser.invalid();
      const pdb = await MobiBookParser.readBytes(file.fd, 0, 78);
      const count = mobiCount(pdb, size);
      if (count === 0) throw MobiBookParser.invalid();
      const table = await MobiBookParser.readBytes(file.fd, 78, count * 8);
      const offsets = Array.from(new Uint32Array(mobiOffsets(table, size)));
      if (offsets.length === 0) throw MobiBookParser.invalid();
      const header = await MobiBookParser.readBytes(file.fd, offsets[0], offsets[1] - offsets[0]);
      const info = MobiBookParser.bookInfo(header, offsets);
      if (info.firstImageRecord >= 0 && coverDirectory.length > 0) {
        info.cover = await MobiBookParser.extractCover(file.fd, info.firstImageRecord,
          offsets, info.textRecords, info, coverDirectory);
      }
      if (consume !== undefined) await MobiBookParser.readText(file.fd, header, info, consume);
      return info;
    } finally {
      await fileIo.close(file);
    }
  }

  private static async readText(fd: number, header: Uint8Array, info: MobiBookInfo,
    consume: (text: string, info: MobiBookInfo, percent: number) => Promise<void>,
    rawFlows: boolean = false): Promise<void> {
    const offsets = info.recordOffsets;
    const records = info.textRecords;
    const recordSize = info.recordSize;
    const compression = info.compression;
    let huff: MobiHuffDecoder | null = null;
    try {
      const load = async (index: number): Promise<Uint8Array> => {
        if (!Number.isInteger(index) || index <= records || index + 1 >= offsets.length) throw MobiBookParser.invalid();
        return MobiBookParser.readBytes(fd, offsets[index], offsets[index + 1] - offsets[index]);
      };
      const layout = await MobiBookParser.textLayout(info, load);
      if (layout.totalLength > records * recordSize) throw MobiBookParser.invalid();
      huff = compression === 17480 ? await MobiHuffDecoder.create(info.huffRecord, info.huffCount, recordSize, load) : null;
      const flags = info.recordFlags;
      const decoder = util.TextDecoder.create(info.encoding);
      const rebuild = info.kf8 && !rawFlows;
      const kf8Text = rebuild ? new Uint8Array(layout.bodyLength) : new Uint8Array(0);
      let decoded = 0;
      for (let batchStart = 1; batchStart <= records; batchStart += 16) {
        const packed: Uint8Array[] = [];
        const batchEnd = Math.min(records + 1, batchStart + 16);
        const lengths = new Uint32Array(batchEnd - batchStart);
        for (let i = batchStart; i < batchEnd; i++) lengths[i - batchStart] = offsets[i + 1] - offsets[i];
        const raw = await MobiBookParser.readBytes(fd, offsets[batchStart], offsets[batchEnd] - offsets[batchStart],
          lengths.length * 1024 * 1024);
        const spans = new Uint32Array(mobiRecordSpans(raw, lengths, flags));
        if (spans.length === 0) throw MobiBookParser.invalid();
        for (let i = 0; i < spans.length; i += 2) packed.push(raw.subarray(spans[i], spans[i + 1]));
        const batch: Uint8Array[] = huff !== null ? await huff.unpackBatch(packed) :
          compression === 2 ? await decodeMobiBatch(packed, recordSize, undefined) : packed;
        for (let item = 0; item < batch.length; item++) {
          const index = batchStart + item;
          const bytes = batch[item];
          if (bytes.length > recordSize) throw MobiBookParser.invalid();
          // KF8 records contain the main HTML flow followed by CSS/SVG flows.
          // Validate the full FDST extent, retaining only the body for text reconstruction.
          const remaining = layout.totalLength - decoded;
          // Some Kindle books end with a separate zero-padding text record.
          if (remaining === 0) {
            if (bytes.some((byte: number): boolean => byte !== 0)) throw MobiBookParser.invalid();
          } else if (index < records && bytes.length > remaining) {
            throw MobiBookParser.invalid();
          }
          const actual = bytes.subarray(0, Math.min(bytes.length, remaining));
          if (rebuild && decoded < kf8Text.length) {
            kf8Text.set(actual.subarray(0, Math.min(actual.length, kf8Text.length - decoded)), decoded);
          }
          decoded += actual.length;
          if (!rebuild) await consume(decoder.decodeToString(actual, { stream: index < records }), info,
            Math.floor(index * 100 / records));
        }
      }
      if (decoded !== layout.totalLength) throw MobiBookParser.invalid();
      if (rebuild) {
        const sections = await Kf8BookText.sections(header, kf8Text, info.encoding, load);
        for (let index = 0; index < sections.length; index++) {
          await consume(sections[index] + '\n<mbp:pagebreak/>\n', info, Math.floor((index + 1) * 100 / sections.length));
        }
      }
    } finally {
      if (huff !== null) huff.release();
    }
  }
}
