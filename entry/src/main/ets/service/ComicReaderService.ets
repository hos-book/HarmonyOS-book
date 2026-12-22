import { Book, Chapter } from '../model/Book';
import { BookSourceService } from './BookSourceService';
import { ReaderImageDimensions } from './rulesource/light/upstream/core/book/ReaderImageDimensions';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { fileUri, fileIo } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { emitter } from '@kit.BasicServicesKit';
import { OnlineTextContentCache } from './text/OnlineTextContentCache';
import { LightSourceRequest } from './rulesource/light/LightSourceRequestPolicy';
import { ReaderCacheFileInfo, ReaderCacheService } from './ReaderCacheService';
import { ComicImageLoader } from './ComicImageLoader';
import { image } from '@kit.ImageKit';
import { LocalTextImage } from './text/LocalTextImage';
import { taskpool } from '@kit.ArkTS';
import { readComicImages } from './ComicImageWorker';

export class ComicPage {
  splitSide: number = 0;
  key: string = '';
  url: string = '';
  index: number = 0;
  width: number = 0;
  height: number = 0;
  // 仅运行期布局状态，不写入图片目录缓存。
  trimWhiteBorderReady: boolean = false;
  sourceUrl: string = '';
  requestUrl: string = '';
  cacheKey: string = '';
  chapterId: string = '';
}

/** Request/source ownership is rebuilt by registerPages; do not repeat it in every disk row. */
class ComicCachedPage {
  key: string;
  url: string;
  index: number;
  width: number;
  height: number;
  constructor(page: ComicPage) {
    this.key = page.key;
    this.url = page.url;
    this.index = page.index;
    this.width = page.width;
    this.height = page.height;
  }
}

export class ComicPageDataSource implements IDataSource {
  private pages: ComicPage[] = [];
  private listeners: DataChangeListener[] = [];
  totalCount(): number { return this.pages.length; }
  getData(index: number): ComicPage { return this.pages[index]; }
  setPages(pages: ComicPage[]): void {
    this.pages = pages;
    for (const listener of this.listeners) listener.onDataReloaded();
  }
  registerDataChangeListener(listener: DataChangeListener): void { this.listeners.push(listener); }
  unregisterDataChangeListener(listener: DataChangeListener): void {
    this.listeners = this.listeners.filter((item: DataChangeListener): boolean => item !== listener);
  }
}

/** 图片由轻页公共核心处理请求头、Cookie 和解密，UI 只消费处理后的图片地址。 */
export class ComicReaderService {
  static splitViews(pages: ComicPage[], order: number): ComicPage[] {
    const result: ComicPage[] = [];
    for (const original of pages) {
      if (order === 0 || original.width <= original.height || original.height <= 0) {
        result.push(original);
        continue;
      }
      for (let index = 0; index < 2; index++) {
        const page = new ComicPage();
        page.splitSide = order === 2 ? 2 - index : index + 1;
        page.key = `${original.key}:half:${page.splitSide}`;
        page.url = original.url;
        page.index = original.index;
        page.width = original.width;
        page.height = original.height;
        page.sourceUrl = original.sourceUrl;
        page.requestUrl = original.requestUrl;
        page.cacheKey = original.cacheKey;
        page.chapterId = original.chapterId;
        result.push(page);
      }
    }
    return result;
  }

  private static pending: Map<string, Promise<ComicPage[]>> = new Map();
  private static requests: Map<string, LightSourceRequest> = new Map();
  private static imagePending: Map<string, Promise<boolean>> = new Map();
  private static chapterPages: Map<string, ComicPage[]> = new Map();
  private static saves: Map<string, Promise<void>> = new Map();
  private static dirtySaves: Set<string> = new Set();

  private static encodePages(pages: ComicPage[]): string {
    return JSON.stringify(pages.map((page: ComicPage): ComicCachedPage => new ComicCachedPage(page)));
  }

  /** 首次布局直接复用页面或图片头缓存中的尺寸。 */
  static reuseImageSize(page: ComicPage, path: string): boolean {
    if (page.width > 0 && page.height > 0) return true;
    const dimensions: number[] | null = ReaderImageDimensions.size(path);
    if (!dimensions) return false;
    page.width = dimensions[0];
    page.height = dimensions[1];
    return true;
  }

  static async prepareImage(page: ComicPage, path: string): Promise<void> {
    if (ComicReaderService.reuseImageSize(page, path)) return;
    let source: image.ImageSource | undefined;
    try {
      const local = path.startsWith('file://') ? new fileUri.FileUri(path).path : path;
      source = image.createImageSource(local);
      const info = await source.getImageInfo();
      if (info.size.width > 0 && info.size.height > 0) {
        page.width = info.size.width;
        page.height = info.size.height;
        ReaderImageDimensions.remember(local, [page.width, page.height]);
      }
    } catch (_error) { /* Image still gets a chance to decode; its error UI handles invalid files. */ }
    finally { if (source) { try { await source.release(); } catch (_error) { } } }
  }

  static async imageReady(page: ComicPage, path: string, context: common.Context): Promise<string> {
    await ComicReaderService.prepareImage(page, path);
    const uri = path.startsWith('/') ? fileUri.getUriFromPath(path) : path;
    if (page.url === uri) return uri;
    page.url = uri;
    // Notify mounted offscreen image nodes before persisting the chapter manifest.
    emitter.emit('app.comic.image.ready');
    const pages = ComicReaderService.chapterPages.get(page.cacheKey);
    if (!pages || pages[page.index] !== page) return page.url;
    const key = page.cacheKey;
    ComicReaderService.dirtySaves.add(key);
    if (!ComicReaderService.saves.has(key)) {
      const save = ComicReaderService.saveImages(context, key).catch((): void => {
        hilog.warn(0x0001, 'ComicReader', 'image manifest save failed');
      }).finally((): void => { ComicReaderService.saves.delete(key); });
      ComicReaderService.saves.set(key, save);
    }
    return page.url;
  }

  private static async saveImages(context: common.Context, key: string): Promise<void> {
    // Coalesce completed images without delaying display or the next download.
    while (ComicReaderService.dirtySaves.has(key)) {
      await new Promise<void>((resolve): void => { setTimeout(resolve, 300); });
      ComicReaderService.dirtySaves.delete(key);
      const pages = ComicReaderService.chapterPages.get(key);
      if (!pages || pages.length === 0) return;
      const complete = pages.every((item: ComicPage): boolean => item.url.startsWith('file://'));
      const startedAt = Date.now();
      const saving = OnlineTextContentCache.write(context, key, ComicReaderService.encodePages(pages));
      if (Date.now() - startedAt >= 8) console.info(`[ComicPerf] manifest-encode ms=${Date.now() - startedAt} pages=${pages.length}`);
      await saving;
      // LightSourceCore registers each materialized image at download time.
      if (complete && ComicReaderService.chapterPages.get(key) === pages) {
        emitter.emit('app.chapter.cache.updated', { data: { chapterId: pages[0].chapterId } });
      }
    }
  }

  /** 目标页优先使用前台图片队列。 */
  static prepareFirstImage(page: ComicPage, context: common.Context, cancelled: () => boolean): void {
    if (page.url.startsWith('file://') || page.url.startsWith('/')) return;
    ComicImageLoader.load(page.sourceUrl, page.url, cancelled, true, page.index + 1)
      .then((path: string): Promise<string> => ComicReaderService.imageReady(page, path, context))
      .catch((): void => {});
  }

  static async preloadNearbyImages(pages: ComicPage[], pageIndex: number, count: number,
    context: common.Context, cancelled: () => boolean,
    keepPage: (index: number) => boolean = (): boolean => true, direction: number = 1): Promise<void> {
    if (!Number.isInteger(pageIndex) || !Number.isInteger(count) || count <= 0) return;
    const tasks: Promise<void>[] = [];
    for (let step = 1; step <= Math.min(count, 20); step++) {
      const index = pageIndex + direction * step;
      if (index < 0 || index >= pages.length) break;
      const page = pages[index];
      if (page.url.startsWith('file://') && page.width > 0 && page.height > 0) continue;
      const stopped = (): boolean => cancelled() || !keepPage(index);
      if (stopped()) continue;
      // The shared loader bounds background downloads to two and prioritizes visible pages.
      tasks.push(ComicImageLoader.load(page.sourceUrl, page.url, stopped, false, page.index + 1).then(async (path: string): Promise<void> => {
        if (!stopped()) await ComicReaderService.imageReady(page, path, context);
      }).catch((): void => {}));
    }
    await Promise.all(tasks);
  }

  /** 图片预取独立于清单加载，进入该章无需等待整章图片下载完。 */
  static async preloadImages(book: Book, chapter: Chapter, pages: ComicPage[], context: common.Context,
    cancelCheck: () => boolean): Promise<boolean> {
    const key = OnlineTextContentCache.key(book.sourceUrl, book.bookUrl || book.id,
      chapter.originSourceValue || chapter.source.value);
    const imageKey = `${key}:images`;
    const pending = ComicReaderService.imagePending.get(imageKey);
    if (pending && !ComicReaderService.requests.get(imageKey)?.isCancelled()) return pending;
    const request = new LightSourceRequest(0);
    request.cancelCheck = cancelCheck;
    ComicReaderService.requests.set(imageKey, request);
    if (!ComicReaderService.chapterPages.has(key)) ComicReaderService.registerPages(book, chapter, key, pages);
    const task = ComicReaderService.fillImages(book, chapter, pages, context, request);
    ComicReaderService.imagePending.set(imageKey, task);
    try { return await task; } finally {
      if (ComicReaderService.imagePending.get(imageKey) === task) {
        ComicReaderService.imagePending.delete(imageKey);
        ComicReaderService.requests.delete(imageKey);
      }
    }
  }

  private static async fillImages(book: Book, chapter: Chapter, pages: ComicPage[], context: common.Context,
    request: LightSourceRequest): Promise<boolean> {
    for (const page of pages) {
      if (request.isCancelled()) return false;
      try {
        const path = await ComicImageLoader.load(book.sourceUrl, page.url,
          (): boolean => request.isCancelled(), false, page.index + 1);
        if (request.isCancelled()) return false;
        await ComicReaderService.imageReady(page, path, context);
      } catch (_error) { return false; }
    }
    if (request.isCancelled()) return false;
    // Offline completeness is checked only after the final coalesced manifest is durable.
    if (pages.length > 0) await ComicReaderService.saves.get(pages[0].cacheKey);
    const complete = (await ComicReaderService.cached(context, book, chapter)).length === pages.length;
    if (complete) emitter.emit('app.chapter.cache.updated', { data: { chapterId: chapter.id } });
    hilog.info(0x0001, 'ComicReader', 'image prefetch complete=%{public}s pages=%{public}d', String(complete), pages.length);
    return complete;
  }

  static cancelPendingExcept(book?: Book, chapter?: Chapter): void {
    const keep = book && chapter ? OnlineTextContentCache.key(book.sourceUrl, book.bookUrl || book.id,
      chapter.originSourceValue || chapter.source.value) : '';
    for (const key of ComicReaderService.requests.keys()) {
      if (key !== keep && key !== `${keep}:images`) ComicReaderService.requests.get(key)?.cancel();
    }
  }

  private static async readImageBatch(pages: ComicPage[], paths: string[], files?: ReaderCacheFileInfo[],
    reuseRequests: boolean = false): Promise<boolean> {
    if (paths.length === 0) return true;
    const needSize = new Uint8Array(paths.length);
    for (let i = 0; i < pages.length; i++) {
      needSize[i] = pages[i].width > 0 && pages[i].height > 0 ? 0 : 1;
    }
    const result = await taskpool.execute(readComicImages, paths, needSize);
    if (!(result instanceof ArrayBuffer)) throw new Error('Comic image batch result');
    const rows = new Uint32Array(result);
    let complete = true;
    for (let i = 0; i < pages.length; i++) {
      const page = pages[i];
      const offset = i * 5;
      const size = rows[offset] + rows[offset + 1] * 4294967296;
      if (size === 0) {
        if (reuseRequests && page.requestUrl && !page.requestUrl.startsWith('file://')) page.url = page.requestUrl;
        else complete = false;
        continue;
      }
      files?.push(new ReaderCacheFileInfo(size, rows[offset + 2]));
      if (rows[offset + 3] > 0 && rows[offset + 4] > 0) {
        page.width = rows[offset + 3];
        page.height = rows[offset + 4];
      }
    }
    return complete;
  }

  static async cached(context: common.Context, book: Book, chapter: Chapter): Promise<ComicPage[]> {
    if (book.id.startsWith('import_') && chapter.source.type === 'file') {
      try { return await ComicReaderService.localPages(context, book, chapter); } catch (_error) { return []; }
    }
    ReaderCacheService.configure(context);
    const key = OnlineTextContentCache.key(book.sourceUrl, book.bookUrl || book.id,
      chapter.originSourceValue || chapter.source.value);
    const saved = await OnlineTextContentCache.read(context, key);
    if (!saved) return [];
    try {
      const pages: ComicPage[] = JSON.parse(saved);
      if (!Array.isArray(pages) || pages.length === 0) return [];
      const paths: string[] = [];
      for (const page of pages) {
        if (typeof page.url !== 'string' || !page.url.startsWith('file://')) return [];
        const path = new fileUri.FileUri(page.url).path;
        if (!path.startsWith(`${context.cacheDir}/comic_images/`)) return [];
        paths.push(path);
      }
      const files: ReaderCacheFileInfo[] = [];
      if (!await ComicReaderService.readImageBatch(pages, paths, files)) return [];
      await ReaderCacheService.record(paths, files);
      return pages;
    } catch (_error) { return []; }
  }

  static async load(book: Book, chapter: Chapter, context?: common.Context,
    force: boolean = false, preload: boolean = false): Promise<ComicPage[]> {
    // 本地图片是书籍原件；强制刷新也不得进入在线缓存删除/重新下载流程。
    if (book.id.startsWith('import_') && chapter.source.type === 'file') {
      if (!context) throw new Error('Local comic context missing');
      return ComicReaderService.localPages(context, book, chapter);
    }
    if (context) ReaderCacheService.configure(context);
    const key = OnlineTextContentCache.key(book.sourceUrl, book.bookUrl || book.id,
      chapter.originSourceValue || chapter.source.value);
    if (force) ComicReaderService.requests.get(`${key}:images`)?.cancel();
    else if (!preload) ComicReaderService.requests.get(`${key}:images`)?.promote();
    const pending = ComicReaderService.pending.get(key);
    if (pending) {
      const request = ComicReaderService.requests.get(key);
      if (!force && !request?.isCancelled()) {
        if (!preload) request?.promote();
        return pending;
      }
      try { await pending; } catch (_error) { /* 强制刷新仍继续 */ }
    }
    const request = new LightSourceRequest(preload ? 0 : 2);
    ComicReaderService.requests.set(key, request);
    const task = ComicReaderService.readOrLoad(book, chapter, key, request, context, force);
    ComicReaderService.pending.set(key, task);
    try { return await task; } finally {
      if (ComicReaderService.pending.get(key) === task) {
        ComicReaderService.pending.delete(key);
        ComicReaderService.requests.delete(key);
      }
    }
  }

  private static async readOrLoad(book: Book, chapter: Chapter, key: string, request: LightSourceRequest,
    context?: common.Context, force: boolean = false): Promise<ComicPage[]> {
    const prepared = ComicReaderService.chapterPages.get(key);
    if (!force && prepared && prepared.length > 0) {
      let reusable = true;
      if (context) {
        const local = prepared.filter((page: ComicPage): boolean => page.url.startsWith('file://'));
        reusable = await ComicReaderService.readImageBatch(local,
          local.map((page: ComicPage): string => new fileUri.FileUri(page.url).path), undefined, true);
      }
      if (request.isCancelled()) throw new Error('Comic request cancelled');
      if (reusable) return prepared;
    }
    if (context) {
      const cached = await ComicReaderService.cached(context, book, chapter);
      if (!force && cached.length > 0) {
        ComicReaderService.registerPages(book, chapter, key, cached);
        return cached;
      }
      if (force) {
        ComicReaderService.chapterPages.delete(key);
        ComicReaderService.dirtySaves.delete(key);
        await ComicReaderService.saves.get(key);
        for (const page of cached) {
          try { await fileIo.unlink(new fileUri.FileUri(page.url).path); } catch (_error) { /* 已清理 */ }
        }
        await OnlineTextContentCache.removeChapter(context, key);
      }
    }
    if (request.isCancelled()) throw new Error('Comic request cancelled');
    const pages = await ComicReaderService.fetch(book, chapter, request);
    if (request.isCancelled()) throw new Error('Comic request cancelled');
    ComicReaderService.registerPages(book, chapter, key, pages);
    if (context && pages.length > 0) {
      const saving = OnlineTextContentCache.write(context, key, ComicReaderService.encodePages(pages))
        .then((): void => { emitter.emit('app.chapter.cache.updated', { data: { chapterId: chapter.id } }); });
      if (request.priority !== 2) await saving;
    }
    return pages;
  }

  private static registerPages(book: Book, chapter: Chapter, key: string, pages: ComicPage[]): void {
    for (const page of pages) {
      page.sourceUrl = book.sourceUrl;
      page.requestUrl = page.requestUrl || page.url;
      page.cacheKey = key;
      page.chapterId = chapter.id;
    }
    ComicReaderService.chapterPages.set(key, pages);
    if (ComicReaderService.chapterPages.size > 8) ComicReaderService.chapterPages.delete(Array.from(ComicReaderService.chapterPages.keys())[0]);
  }

  private static async fetch(book: Book, chapter: Chapter, request: LightSourceRequest): Promise<ComicPage[]> {
    const result = await BookSourceService.getSourceChapterContent(book,
      chapter.originSourceValue || chapter.source.value, chapter.variables, request, true);
    hilog.info(0x0001, 'ComicReader',
      'resolved type=%{public}s images=%{public}d local=%{public}d deferred=%{public}s rich=%{public}d text=%{public}d',
      result.mediaType, result.imageUrls?.length ?? -1,
      result.imageUrls.filter((url: string): boolean => url.startsWith('/') || url.startsWith('file://')).length,
      'true', result.richContent?.length ?? -1, result.content?.length ?? -1);
    const pages: ComicPage[] = [];
    const occurrences = new Map<string, number>();
    for (let index = 0; index < result.imageUrls.length; index++) {
      const url = result.imageUrls[index];
      if (!url) continue;
      const page = new ComicPage();
      // The shared engine returns sandbox paths for downloaded/decrypted images.
      // ArkUI Image needs a file URI; a bare path is interpreted as a resource asset.
      page.url = url.startsWith('/') ? fileUri.getUriFromPath(url) : url;
      page.index = pages.length;
      const occurrence = occurrences.get(url) ?? 0;
      occurrences.set(url, occurrence + 1);
      page.key = `${chapter.id}:${url}:${occurrence}`;
      page.width = result.imageSizes[index * 2];
      page.height = result.imageSizes[index * 2 + 1];
      pages.push(page);
    }
    return pages;
  }

  private static async localPages(context: common.Context, book: Book, chapter: Chapter): Promise<ComicPage[]> {
    if (!/^import_[A-Za-z0-9_]+$/.test(book.id)) throw new Error('Invalid local comic');
    const directory = `${context.filesDir}/ebooks/${book.id}/`;
    const path = chapter.source.value;
    if (!path.startsWith(directory) || !/^\d+\.txt$/.test(path.substring(directory.length)) ||
      (await fileIo.stat(path)).size > 256 * 1024) throw new Error('Invalid local comic chapter');
    const content = await fileIo.readText(path);
    const pattern = LocalTextImage.pattern();
    const pages: ComicPage[] = [];
    const paths: string[] = [];
    let match = pattern.exec(content);
    while (match !== null) {
      const imagePath = match[1];
      if (!imagePath.startsWith(directory) || !/^image_\d+_\d+\.img$/.test(imagePath.substring(directory.length))) {
        throw new Error('Local comic image missing');
      }
      paths.push(imagePath);
      const page = new ComicPage();
      page.index = pages.length;
      page.key = `${chapter.id}:${imagePath}:${pages.length}`;
      page.url = fileUri.getUriFromPath(imagePath);
      page.requestUrl = page.url;
      page.chapterId = chapter.id;
      pages.push(page);
      match = pattern.exec(content);
    }
    if (!await ComicReaderService.readImageBatch(pages, paths)) throw new Error('Local comic image missing');
    return pages;
  }

  static async localPageOffset(book: Book, chapter: Chapter, charOffset: number): Promise<number> {
    if (!/^import_[A-Za-z0-9_]+$/.test(book.id) || chapter.source.type !== 'file') return 0;
    const content = await fileIo.readText(chapter.source.value);
    const pattern = LocalTextImage.pattern();
    let index = -1;
    let match = pattern.exec(content);
    while (match !== null && match.index <= charOffset) { index++; match = pattern.exec(content); }
    return Math.max(0, index);
  }
}
