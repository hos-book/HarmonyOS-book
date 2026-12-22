import { AppLocale } from '../../utils/AppLocale';
import { fileIo } from '@kit.CoreFileKit';
import { zlib } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';
import { extractZipEntry, readEpubEntries, zipDirectory, zipFooter } from 'libhsda_core.so';

class EpubZipEntry {
  path: string = '';
  offset: number = 0;
  compressed: number = 0;
  size: number = 0;
  method: number = 0;
  flags: number = 0;
  crc: number = 0;
}

/** 按中央目录随机读取 ZIP 条目；不把原书路径直接解压到文件系统。 */
export class EpubArchive {
  static readonly MAX_FILE: number = 3 * 1024 * 1024 * 1024;
  static readonly MAX_EXPANDED: number = 6 * 1024 * 1024 * 1024;
  static readonly MAX_RESOURCE: number = 64 * 1024 * 1024;
  expandedSize: number = 0;
  private file: fileIo.File | null = null;
  private size: number = 0;
  private entries: Map<string, EpubZipEntry> = new Map();

  static async open(path: string): Promise<EpubArchive> {
    const archive = new EpubArchive();
    archive.file = await fileIo.open(path, fileIo.OpenMode.READ_ONLY);
    try {
      archive.size = (await fileIo.stat(archive.file.fd)).size;
      if (archive.size > EpubArchive.MAX_FILE) throw new Error('EPUB_SIZE_LIMIT');
      await archive.index();
      return archive;
    } catch (error) {
      await archive.close();
      throw new Error(error instanceof Error ? error.message : String(error));
    }
  }

  async close(): Promise<void> {
    const file = this.file;
    this.file = null;
    if (file !== null) await fileIo.close(file);
  }

  has(path: string): boolean { return this.entries.has(path); }
  paths(): string[] { return Array.from(this.entries.keys()); }

  async extract(path: string, destination: number): Promise<void> {
    const entry = this.entries.get(path);
    if (!this.file || !entry) throw new Error('zip_entry');
    await extractZipEntry(this.file.fd, this.size,
      [entry.offset, entry.compressed, entry.size, entry.method], destination);
  }
  resourceSize(path: string): number { return this.entries.get(path)?.size ?? 0; }

  private async bytes(offset: number, length: number): Promise<ArrayBuffer> {
    if (this.file === null || !Number.isSafeInteger(offset) || !Number.isSafeInteger(length) ||
      offset < 0 || length < 0 || length > EpubArchive.MAX_RESOURCE || offset + length > this.size) {
      throw new Error(AppLocale.text($r('app.string.localized_epub_archive_001')));
    }
    const result = new ArrayBuffer(length);
    let at = 0;
    while (at < length) {
      const chunk = at === 0 ? result : new ArrayBuffer(length - at);
      const count = await fileIo.read(this.file.fd, chunk, { offset: offset + at, length: chunk.byteLength });
      if (count <= 0) throw new Error(AppLocale.text($r('app.string.localized_epub_archive_002')));
      if (at > 0) new Uint8Array(result).set(new Uint8Array(chunk, 0, count), at);
      at += count;
    }
    return result;
  }

  private async footer(offset: number, length: number, part: number): Promise<Float64Array> {
    const fields = new Float64Array(zipFooter(new Uint8Array(await this.bytes(offset, length)), part));
    if (fields[0] === 3) throw new Error(AppLocale.text($r('app.string.localized_epub_archive_003')));
    if (fields[0] === 4) throw new Error(AppLocale.text($r('app.string.localized_epub_archive_004')));
    if (fields[0] === 6) throw new Error(AppLocale.text($r('app.string.localized_epub_archive_006')));
    if (fields[0] === 7) throw new Error(AppLocale.text($r('app.string.localized_epub_archive_007')));
    if (fields[0] === 8) throw new Error(AppLocale.text($r('app.string.localized_epub_archive_008')));
    return fields;
  }

  private async index(): Promise<void> {
    if (this.size < 22) throw new Error(AppLocale.text($r('app.string.localized_epub_archive_005')));
    const tailStart = Math.max(0, this.size - 65557);
    let fields = await this.footer(tailStart, this.size - tailStart, 0);
    const end = fields[4];
    if (fields[5] === 1) {
      const locator = await this.footer(tailStart + end - 20, 20, 1);
      fields = await this.footer(locator[1], 56, 2);
    }
    const count = fields[1];
    const length = fields[2];
    const offset = fields[3];
    if (count > 50000 || length > 16 * 1024 * 1024 || offset + length > tailStart + end) {
      throw new Error(AppLocale.text($r('app.string.localized_epub_archive_009')));
    }
    const directory = await this.bytes(offset, length);
    const rows = new Float64Array(zipDirectory(new Uint8Array(directory), count));
    if (rows[0] === 3) throw new Error(AppLocale.text($r('app.string.localized_epub_archive_003')));
    if (rows[0] === 4) throw new Error(AppLocale.text($r('app.string.localized_epub_archive_004')));
    if (rows[0] === 10) throw new Error(AppLocale.text($r('app.string.localized_epub_archive_010')));
    if (rows[0] === 11) throw new Error(AppLocale.text($r('app.string.localized_epub_archive_011')));
    if (rows[0] === 13) throw new Error(AppLocale.text($r('app.string.localized_epub_archive_013')));
    for (let at = 1; at < rows.length; at += 8) {
      const entry = new EpubZipEntry();
      const name = new Uint8Array(directory, rows[at], rows[at + 1]);
      entry.flags = rows[at + 2];
      entry.method = rows[at + 3];
      entry.crc = rows[at + 4];
      entry.size = rows[at + 5];
      entry.compressed = rows[at + 6];
      entry.offset = rows[at + 7];
      try { entry.path = util.TextDecoder.create('utf-8', { fatal: true }).decodeToString(name); }
      catch (_encoding) { entry.path = util.TextDecoder.create('gb18030').decodeToString(name); }
      if (!entry.path || entry.path.startsWith('/') || /[\u0000-\u001f\\]/.test(entry.path) ||
        entry.path.split('/').some((part: string): boolean => part === '..' || part === '.')) throw new Error(AppLocale.text($r('app.string.localized_epub_archive_012')));
      this.expandedSize += entry.size;
      if (this.expandedSize > EpubArchive.MAX_EXPANDED) throw new Error('EPUB_EXPANDED_LIMIT');
      if (!entry.path.endsWith('/')) {
        const previous = this.entries.get(entry.path);
        if (previous !== undefined && (previous.size !== entry.size || previous.crc !== entry.crc)) {
          throw new Error(AppLocale.text($r('app.string.localized_epub_archive_014')));
        }
        this.entries.set(entry.path, entry);
      }
    }
  }

  async read(path: string, maximum: number = EpubArchive.MAX_RESOURCE): Promise<ArrayBuffer> {
    return (await this.readBatch([path], maximum))[0];
  }

  /** ZIP entries share one background read/decompression task and preserve caller order. */
  async readBatch(paths: string[], maximum: number = EpubArchive.MAX_RESOURCE): Promise<ArrayBuffer[]> {
    if (this.file === null) throw new Error(AppLocale.text($r('app.string.localized_epub_archive_015')));
    const entries: EpubZipEntry[] = [];
    const descriptors: number[] = [];
    for (let index = 0; index < paths.length; index++) {
      const entry = this.entries.get(paths[index]);
      if (entry === undefined) throw new Error(AppLocale.text($r('app.string.localized_epub_archive_016')));
      if (entry.size > maximum || entry.compressed > EpubArchive.MAX_RESOURCE) throw new Error(AppLocale.text($r('app.string.localized_epub_archive_017')));
      entries.push(entry);
      descriptors.push(entry.offset, entry.compressed, entry.size, entry.method);
    }
    const outputs: ArrayBuffer[] = await readEpubEntries(this.file.fd, this.size, descriptors);
    for (let index = 0; index < entries.length; index++) {
      const entry = entries[index];
      const output: ArrayBuffer = outputs[index];
      if (output.byteLength !== entry.size || ((await (await zlib.createChecksum()).crc32(0, output)) >>> 0) !== entry.crc) {
        throw new Error(AppLocale.text($r('app.string.localized_epub_archive_018')));
      }
    }
    return outputs;
  }
}
