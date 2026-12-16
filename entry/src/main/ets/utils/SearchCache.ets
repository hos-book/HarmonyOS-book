import { Book, Chapter } from '../model/Book';
import { BookCoverPolicy } from './BookCoverPolicy';
import { BookPresentation } from '../model/BookPresentation';
import { BookMetadataPolicy } from './BookMetadataPolicy';

/** 最大缓存条目数，防止内存无限增长 */
const MAX_CACHE_SIZE = 80;

const searchCache: Map<string, Book> = new Map();

@ObservedV2
class DetailRatings {
  @Trace private values: Map<string, number> = new Map<string, number>();

  display(id: string, rating: number | undefined, kind: string): number {
    return this.values.get(id) ?? BookMetadataPolicy.rating(rating, kind);
  }

  publish(book: Book): void {
    const value = BookMetadataPolicy.rating(book.rating, book.category);
    if (value > 0 && this.values.get(book.id) !== value) this.values.set(book.id, value);
  }

  remove(id: string): void {
    this.values.delete(id);
  }

  clear(): void {
    this.values.clear();
  }
}

export class SearchCache {
  static readonly ratings = new DetailRatings();

  static restoreMetadata(book: Book, saved: Book): void {
    BookCoverPolicy.merge(book, saved);
    if (book.rating <= 0 && saved.rating > 0) book.rating = saved.rating;
    book.author = book.author || saved.author;
    book.intro = book.intro || saved.intro;
    book.category = book.category || saved.category;
    book.completed = book.completed ?? saved.completed;
    book.wordCount = book.wordCount || saved.wordCount;
    book.latestChapterTitle = book.latestChapterTitle || saved.latestChapterTitle;
    book.updateTime = book.updateTime || saved.updateTime;
  }

  static restoreAudioVariables(book: Book, catalog: Book): void {
    const saved = catalog.variables;
    if (!saved || !saved['__audioTocDefinition'] || book.sourceUrl !== catalog.sourceUrl) return;
    const variables: Record<string, string> = {};
    for (const key of Object.keys(saved)) {
      if (key !== '__audioTocDefinition') variables[key] = saved[key];
    }
    const current = book.variables;
    if (current) {
      for (const key of Object.keys(current)) variables[key] = current[key];
    }
    // 仅共享整份目录时，才将整本书标为已按当前规则生成。
    if (book.chapters === catalog.chapters) variables['__audioTocDefinition'] = saved['__audioTocDefinition'];
    book.variables = variables;
  }

  static put(book: Book): void {
    const id = book.id;
    const existing = searchCache.get(id);
    if (existing && existing.chapters.length > 0 && book.chapters.length === 0 && book.tocComplete !== false) {
      book.chapters = existing.chapters;
      SearchCache.restoreMetadata(book, existing);
      book.tocComplete = existing.tocComplete;
      SearchCache.restoreAudioVariables(book, existing);
      if (book.chapterCount < existing.chapters.length) {
        book.chapterCount = existing.chapters.length;
      }
    } else if (existing) {
      BookCoverPolicy.merge(book, existing);
    }
    BookPresentation.apply(book);
    // 若已存在先删除，确保重新插入后在 Map 末尾（LRU 顺序）
    if (searchCache.has(id)) {
      searchCache.delete(id);
    }
    searchCache.set(id, book);
    // 超出上限时淘汰最早的条目
    while (searchCache.size > MAX_CACHE_SIZE) {
      const firstKey = searchCache.keys().next();
      if (firstKey.done) break;
      searchCache.delete(firstKey.value as string);
    }
  }

  static get(id: string): Book | null {
    const book = searchCache.get(id);
    if (!book) return null;
    // LRU：命中后移到末尾，延长生命周期
    searchCache.delete(id);
    searchCache.set(id, book);
    return book;
  }

  static remove(id: string): void {
    if (!id) return;
    searchCache.delete(id);
  }

  static clear(): void {
    searchCache.clear();
  }

  static invalidateSources(sourceUrls: Set<string>,
    beforeInvalidate?: (bookId: string, chapters: Chapter[]) => void,
    protectedIds?: Set<string> | null): string[] {
    const ids: string[] = [];
    for (const book of searchCache.values()) {
      if (!sourceUrls.has(book.sourceUrl)) continue;
      if (beforeInvalidate !== undefined) beforeInvalidate(book.id, book.chapters);
      if (protectedIds !== null && (protectedIds === undefined || !protectedIds.has(book.id))) {
        book.chapters = [];
        book.totalDuration = 0;
      }
      book.tocComplete = false;
      book.variables = {};
      ids.push(book.id);
    }
    return ids;
  }

  static size(): number {
    return searchCache.size;
  }
}
